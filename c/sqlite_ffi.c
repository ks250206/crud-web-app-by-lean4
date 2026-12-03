#include <lean/lean.h>
#include <sqlite3.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

/* ============================================================
 * External object wrappers for sqlite3 and sqlite3_stmt
 * ============================================================ */

typedef struct {
    sqlite3 *db;
} lean_sqlite_db;

typedef struct {
    sqlite3_stmt *stmt;
    lean_object *db_obj; /* retain DB while statement is alive */
} lean_sqlite_stmt;

static lean_external_class *g_sqlite_db_class = NULL;
static lean_external_class *g_sqlite_stmt_class = NULL;

static void sqlite_db_finalizer(void *ptr) {
    lean_sqlite_db *wrapper = (lean_sqlite_db *)ptr;
    if (wrapper) {
        if (wrapper->db) {
            sqlite3_close_v2(wrapper->db);
            wrapper->db = NULL;
        }
        free(wrapper);
    }
}

static void sqlite_stmt_finalizer(void *ptr) {
    lean_sqlite_stmt *wrapper = (lean_sqlite_stmt *)ptr;
    if (wrapper) {
        if (wrapper->stmt) {
            sqlite3_finalize(wrapper->stmt);
            wrapper->stmt = NULL;
        }
        if (wrapper->db_obj) {
            lean_dec(wrapper->db_obj);
            wrapper->db_obj = NULL;
        }
        free(wrapper);
    }
}

static void noop_foreach(void *ptr, b_lean_obj_arg f) {
    (void)ptr;
    (void)f;
}

static lean_external_class *get_sqlite_db_class(void) {
    if (!g_sqlite_db_class) {
        g_sqlite_db_class = lean_register_external_class(sqlite_db_finalizer, noop_foreach);
    }
    return g_sqlite_db_class;
}

static lean_external_class *get_sqlite_stmt_class(void) {
    if (!g_sqlite_stmt_class) {
        g_sqlite_stmt_class = lean_register_external_class(sqlite_stmt_finalizer, noop_foreach);
    }
    return g_sqlite_stmt_class;
}

static lean_obj_res mk_sqlite_error(const char *prefix, const char *msg) {
    size_t n1 = strlen(prefix);
    size_t n2 = msg ? strlen(msg) : 0;
    char *buf = (char *)malloc(n1 + 2 + n2 + 1);
    if (!buf) {
        return lean_io_result_mk_error(lean_mk_io_user_error(lean_mk_string("SQLite error (out of memory)")));
    }
    memcpy(buf, prefix, n1);
    buf[n1] = ':';
    buf[n1 + 1] = ' ';
    if (msg && n2 > 0) {
        memcpy(buf + n1 + 2, msg, n2);
    }
    buf[n1 + 2 + n2] = '\0';
    lean_object *s = lean_mk_string(buf);
    free(buf);
    return lean_io_result_mk_error(lean_mk_io_user_error(s));
}

/* ============================================================
 * Database lifecycle
 * ============================================================ */

LEAN_EXPORT lean_obj_res lean_sqlite_open(b_lean_obj_arg path_obj, lean_obj_arg w) {
    (void)w;
    const char *path = lean_string_cstr(path_obj);
    sqlite3 *db = NULL;
    int flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX;
    int rc = sqlite3_open_v2(path, &db, flags, NULL);
    if (rc != SQLITE_OK) {
        const char *err = db ? sqlite3_errmsg(db) : "failed to allocate sqlite3 handle";
        lean_obj_res res = mk_sqlite_error("sqlite3_open_v2", err);
        if (db) {
            sqlite3_close_v2(db);
        }
        return res;
    }

    sqlite3_busy_timeout(db, 5000);
    sqlite3_exec(db, "PRAGMA foreign_keys = ON;", NULL, NULL, NULL);

    lean_sqlite_db *wrapper = (lean_sqlite_db *)malloc(sizeof(lean_sqlite_db));
    if (!wrapper) {
        sqlite3_close_v2(db);
        return mk_sqlite_error("sqlite3_open_v2", "out of memory");
    }
    wrapper->db = db;

    lean_object *obj = lean_alloc_external(get_sqlite_db_class(), wrapper);
    return lean_io_result_mk_ok(obj);
}

LEAN_EXPORT lean_obj_res lean_sqlite_close(b_lean_obj_arg db_obj, lean_obj_arg w) {
    (void)w;
    lean_sqlite_db *wrapper = (lean_sqlite_db *)lean_get_external_data(db_obj);
    if (wrapper && wrapper->db) {
        int rc = sqlite3_close_v2(wrapper->db);
        wrapper->db = NULL;
        if (rc != SQLITE_OK) {
            return mk_sqlite_error("sqlite3_close_v2", sqlite3_errstr(rc));
        }
    }
    return lean_io_result_mk_ok(lean_box(0));
}

LEAN_EXPORT lean_obj_res lean_sqlite_exec(b_lean_obj_arg db_obj, b_lean_obj_arg sql_obj, lean_obj_arg w) {
    (void)w;
    lean_sqlite_db *wrapper = (lean_sqlite_db *)lean_get_external_data(db_obj);
    if (!wrapper || !wrapper->db) {
        return mk_sqlite_error("sqlite3_exec", "database is closed");
    }
    const char *sql = lean_string_cstr(sql_obj);
    char *errmsg = NULL;
    int rc = sqlite3_exec(wrapper->db, sql, NULL, NULL, &errmsg);
    if (rc != SQLITE_OK) {
        lean_obj_res res = mk_sqlite_error("sqlite3_exec", errmsg ? errmsg : sqlite3_errmsg(wrapper->db));
        if (errmsg) {
            sqlite3_free(errmsg);
        }
        return res;
    }
    return lean_io_result_mk_ok(lean_box(0));
}

/* ============================================================
 * Prepared statements
 * ============================================================ */

LEAN_EXPORT lean_obj_res lean_sqlite_prepare(b_lean_obj_arg db_obj, b_lean_obj_arg sql_obj, lean_obj_arg w) {
    (void)w;
    lean_sqlite_db *db_wrapper = (lean_sqlite_db *)lean_get_external_data(db_obj);
    if (!db_wrapper || !db_wrapper->db) {
        return mk_sqlite_error("sqlite3_prepare_v2", "database is closed");
    }
    const char *sql = lean_string_cstr(sql_obj);
    size_t sql_len = lean_string_size(sql_obj) - 1;
    sqlite3_stmt *stmt = NULL;
    int rc = sqlite3_prepare_v2(db_wrapper->db, sql, (int)sql_len, &stmt, NULL);
    if (rc != SQLITE_OK) {
        return mk_sqlite_error("sqlite3_prepare_v2", sqlite3_errmsg(db_wrapper->db));
    }

    lean_sqlite_stmt *stmt_wrapper = (lean_sqlite_stmt *)malloc(sizeof(lean_sqlite_stmt));
    if (!stmt_wrapper) {
        sqlite3_finalize(stmt);
        return mk_sqlite_error("sqlite3_prepare_v2", "out of memory");
    }
    stmt_wrapper->stmt = stmt;
    lean_inc(db_obj);
    stmt_wrapper->db_obj = db_obj;

    lean_object *obj = lean_alloc_external(get_sqlite_stmt_class(), stmt_wrapper);
    return lean_io_result_mk_ok(obj);
}

LEAN_EXPORT lean_obj_res lean_sqlite_bind_text(
    b_lean_obj_arg stmt_obj, uint32_t idx, b_lean_obj_arg val_obj, lean_obj_arg w) {
    (void)w;
    lean_sqlite_stmt *wrapper = (lean_sqlite_stmt *)lean_get_external_data(stmt_obj);
    if (!wrapper || !wrapper->stmt) {
        return mk_sqlite_error("sqlite3_bind_text", "statement is finalized");
    }
    const char *val = lean_string_cstr(val_obj);
    size_t len = lean_string_size(val_obj) - 1;
    int rc = sqlite3_bind_text(wrapper->stmt, (int)idx, val, (int)len, SQLITE_TRANSIENT);
    if (rc != SQLITE_OK) {
        return mk_sqlite_error("sqlite3_bind_text", sqlite3_errstr(rc));
    }
    return lean_io_result_mk_ok(lean_box(0));
}

LEAN_EXPORT lean_obj_res lean_sqlite_bind_int64(
    b_lean_obj_arg stmt_obj, uint32_t idx, uint64_t val_bits, lean_obj_arg w) {
    (void)w;
    lean_sqlite_stmt *wrapper = (lean_sqlite_stmt *)lean_get_external_data(stmt_obj);
    if (!wrapper || !wrapper->stmt) {
        return mk_sqlite_error("sqlite3_bind_int64", "statement is finalized");
    }
    int64_t val = (int64_t)val_bits;
    int rc = sqlite3_bind_int64(wrapper->stmt, (int)idx, (sqlite3_int64)val);
    if (rc != SQLITE_OK) {
        return mk_sqlite_error("sqlite3_bind_int64", sqlite3_errstr(rc));
    }
    return lean_io_result_mk_ok(lean_box(0));
}

LEAN_EXPORT lean_obj_res lean_sqlite_step(b_lean_obj_arg stmt_obj, lean_obj_arg w) {
    (void)w;
    lean_sqlite_stmt *wrapper = (lean_sqlite_stmt *)lean_get_external_data(stmt_obj);
    if (!wrapper || !wrapper->stmt) {
        return mk_sqlite_error("sqlite3_step", "statement is finalized");
    }
    int rc = sqlite3_step(wrapper->stmt);
    if (rc == SQLITE_ROW) {
        return lean_io_result_mk_ok(lean_box_uint32(1));
    }
    if (rc == SQLITE_DONE) {
        return lean_io_result_mk_ok(lean_box_uint32(0));
    }
    sqlite3 *db = sqlite3_db_handle(wrapper->stmt);
    return mk_sqlite_error("sqlite3_step", db ? sqlite3_errmsg(db) : sqlite3_errstr(rc));
}

LEAN_EXPORT lean_obj_res lean_sqlite_column_int64(b_lean_obj_arg stmt_obj, uint32_t col, lean_obj_arg w) {
    (void)w;
    lean_sqlite_stmt *wrapper = (lean_sqlite_stmt *)lean_get_external_data(stmt_obj);
    if (!wrapper || !wrapper->stmt) {
        return mk_sqlite_error("sqlite3_column_int64", "statement is finalized");
    }
    sqlite3_int64 val = sqlite3_column_int64(wrapper->stmt, (int)col);
    return lean_io_result_mk_ok(lean_box_uint64((uint64_t)(int64_t)val));
}

LEAN_EXPORT lean_obj_res lean_sqlite_column_text(b_lean_obj_arg stmt_obj, uint32_t col, lean_obj_arg w) {
    (void)w;
    lean_sqlite_stmt *wrapper = (lean_sqlite_stmt *)lean_get_external_data(stmt_obj);
    if (!wrapper || !wrapper->stmt) {
        return mk_sqlite_error("sqlite3_column_text", "statement is finalized");
    }
    const unsigned char *txt = sqlite3_column_text(wrapper->stmt, (int)col);
    int nbytes = sqlite3_column_bytes(wrapper->stmt, (int)col);
    if (!txt || nbytes <= 0) {
        return lean_io_result_mk_ok(lean_mk_string(""));
    }
    return lean_io_result_mk_ok(lean_mk_string_from_bytes((const char *)txt, (size_t)nbytes));
}

LEAN_EXPORT lean_obj_res lean_sqlite_finalize(b_lean_obj_arg stmt_obj, lean_obj_arg w) {
    (void)w;
    lean_sqlite_stmt *wrapper = (lean_sqlite_stmt *)lean_get_external_data(stmt_obj);
    if (wrapper && wrapper->stmt) {
        sqlite3_finalize(wrapper->stmt);
        wrapper->stmt = NULL;
    }
    return lean_io_result_mk_ok(lean_box(0));
}

LEAN_EXPORT lean_obj_res lean_sqlite_last_insert_rowid(b_lean_obj_arg db_obj, lean_obj_arg w) {
    (void)w;
    lean_sqlite_db *wrapper = (lean_sqlite_db *)lean_get_external_data(db_obj);
    if (!wrapper || !wrapper->db) {
        return mk_sqlite_error("sqlite3_last_insert_rowid", "database is closed");
    }
    sqlite3_int64 id = sqlite3_last_insert_rowid(wrapper->db);
    return lean_io_result_mk_ok(lean_box_uint64((uint64_t)(int64_t)id));
}

LEAN_EXPORT lean_obj_res lean_sqlite_changes(b_lean_obj_arg db_obj, lean_obj_arg w) {
    (void)w;
    lean_sqlite_db *wrapper = (lean_sqlite_db *)lean_get_external_data(db_obj);
    if (!wrapper || !wrapper->db) {
        return mk_sqlite_error("sqlite3_changes", "database is closed");
    }
    int n = sqlite3_changes(wrapper->db);
    return lean_io_result_mk_ok(lean_box_uint32((uint32_t)(n < 0 ? 0 : n)));
}
