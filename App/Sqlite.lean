import Std.Sync.Mutex

namespace App.Sqlite

private opaque RawDbPointed : NonemptyType
def RawDb : Type := RawDbPointed.type
instance : Nonempty RawDb := RawDbPointed.property

private opaque RawStmtPointed : NonemptyType
def RawStmt : Type := RawStmtPointed.type
instance : Nonempty RawStmt := RawStmtPointed.property

@[extern "lean_sqlite_open"]
opaque rawOpen (path : @& String) : IO RawDb

@[extern "lean_sqlite_close"]
opaque rawClose (db : @& RawDb) : IO Unit

@[extern "lean_sqlite_exec"]
opaque rawExec (db : @& RawDb) (sql : @& String) : IO Unit

@[extern "lean_sqlite_prepare"]
opaque rawPrepare (db : @& RawDb) (sql : @& String) : IO RawStmt

@[extern "lean_sqlite_bind_text"]
opaque rawBindText (stmt : @& RawStmt) (idx : UInt32) (val : @& String) : IO Unit

@[extern "lean_sqlite_bind_int64"]
opaque rawBindInt64 (stmt : @& RawStmt) (idx : UInt32) (val : UInt64) : IO Unit

@[extern "lean_sqlite_step"]
opaque rawStep (stmt : @& RawStmt) : IO UInt32

@[extern "lean_sqlite_column_int64"]
opaque rawColumnInt64 (stmt : @& RawStmt) (col : UInt32) : IO UInt64

@[extern "lean_sqlite_column_text"]
opaque rawColumnText (stmt : @& RawStmt) (col : UInt32) : IO String

@[extern "lean_sqlite_finalize"]
opaque rawFinalize (stmt : @& RawStmt) : IO Unit

@[extern "lean_sqlite_last_insert_rowid"]
opaque rawLastInsertRowId (db : @& RawDb) : IO UInt64

@[extern "lean_sqlite_changes"]
opaque rawChanges (db : @& RawDb) : IO UInt32

/-- Bound parameter value for parameterized SQL queries (prevents SQL injection). -/
inductive Param where
  | text (val : String)
  | int (val : Nat)

/-- Step result of a prepared statement. -/
inductive StepResult where
  | row
  | done
  deriving BEq

/-- Thread-safe SQLite database handle guarded by `Std.Mutex`. -/
structure Database where
  mutex : Std.Mutex RawDb

namespace Database

def openFile (path : String) : IO Database := do
  let raw ← rawOpen path
  let mutex ← Std.Mutex.new raw
  return { mutex }

def close (db : Database) : IO Unit :=
  db.mutex.atomically do
    let raw ← get
    rawClose raw

/-- Execute a DDL/utility statement without parameters. -/
def exec (db : Database) (sql : String) : IO Unit :=
  db.mutex.atomically do
    let raw ← get
    rawExec raw sql

private def bindParams (stmt : RawStmt) (params : List Param) : IO Unit := do
  let mut idx : UInt32 := 1
  for p in params do
    match p with
    | .text s => rawBindText stmt idx s
    | .int n => rawBindInt64 stmt idx n.toUInt64
    idx := idx + 1

private def withStmt (raw : RawDb) (sql : String) (params : List Param)
    (f : RawStmt → IO α) : IO α := do
  let stmt ← rawPrepare raw sql
  try
    bindParams stmt params
    f stmt
  finally
    rawFinalize stmt

/-- Execute an INSERT statement and return the newly inserted row ID. -/
def insert (db : Database) (sql : String) (params : List Param) : IO Nat :=
  db.mutex.atomically do
    let raw ← get
    withStmt raw sql params fun stmt => do
      let _ ← rawStep stmt
      let rowId ← rawLastInsertRowId raw
      return rowId.toNat

/-- Execute an UPDATE or DELETE statement and return the number of affected rows. -/
def execute (db : Database) (sql : String) (params : List Param) : IO Nat :=
  db.mutex.atomically do
    let raw ← get
    withStmt raw sql params fun stmt => do
      let _ ← rawStep stmt
      let count ← rawChanges raw
      return count.toNat

/-- Execute a SELECT query and map each row using `decodeRow`. -/
def query (db : Database) (sql : String) (params : List Param)
    (decodeRow : RawStmt → IO α) : IO (List α) :=
  db.mutex.atomically do
    let raw ← get
    withStmt raw sql params fun stmt => do
      let mut acc : Array α := #[]
      while true do
        let rc ← rawStep stmt
        if rc == 1 then
          let item ← decodeRow stmt
          acc := acc.push item
        else
          break
      return acc.toList

/-- Execute a SELECT query and return the first row if present. -/
def queryOne (db : Database) (sql : String) (params : List Param)
    (decodeRow : RawStmt → IO α) : IO (Option α) :=
  db.mutex.atomically do
    let raw ← get
    withStmt raw sql params fun stmt => do
      let rc ← rawStep stmt
      if rc == 1 then
        some <$> decodeRow stmt
      else
        return none

end Database

def columnNat (stmt : RawStmt) (col : UInt32) : IO Nat := do
  let v ← rawColumnInt64 stmt col
  return v.toNat

def columnText (stmt : RawStmt) (col : UInt32) : IO String :=
  rawColumnText stmt col

end App.Sqlite
