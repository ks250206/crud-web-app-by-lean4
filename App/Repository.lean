import App.Domain
import App.Validation
import App.Sqlite

namespace App.Repository

open App.Sqlite

/-- SQLite schema with CHECK constraints mirroring our Lean 4 formal specifications. -/
def initSchema (db : Database) : IO Unit := do
  db.exec "
    CREATE TABLE IF NOT EXISTS tasks (
      id          INTEGER PRIMARY KEY AUTOINCREMENT,
      title       TEXT    NOT NULL CHECK (length(title) >= 1 AND length(title) <= 100),
      description TEXT    NOT NULL DEFAULT '' CHECK (length(description) <= 500),
      priority    INTEGER NOT NULL DEFAULT 3 CHECK (priority >= 1 AND priority <= 5),
      status      TEXT    NOT NULL DEFAULT 'todo' CHECK (status IN ('todo', 'in_progress', 'done')),
      created_at  TEXT    NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now')),
      updated_at  TEXT    NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
    );
  "

/--
Decode a SQLite row back into a proof-carrying `Task`.
Re-verifies all invariants on read so even an externally mutated DB file
cannot smuggle invalid values into the domain layer!
-/
private def decodeTaskRow (stmt : RawStmt) : IO Task := do
  let rawId ← columnNat stmt 0
  let rawTitle ← columnText stmt 1
  let rawDesc ← columnText stmt 2
  let rawPrio ← columnNat stmt 3
  let rawStatus ← columnText stmt 4
  let createdAt ← columnText stmt 5
  let updatedAt ← columnText stmt 6

  let id ← match validateId rawId with
    | .ok v => pure v
    | .error _ => throw <| IO.userError s!"DB corruption: non-positive task id {rawId}"
  let title ← match validateTitle rawTitle with
    | .ok v => pure v
    | .error _ => throw <| IO.userError s!"DB corruption: invalid task title '{rawTitle}'"
  let description ← match validateDescription rawDesc with
    | .ok v => pure v
    | .error _ => throw <| IO.userError s!"DB corruption: invalid task description"
  let priority ← match validatePriority rawPrio with
    | .ok v => pure v
    | .error _ => throw <| IO.userError s!"DB corruption: invalid priority {rawPrio}"
  let status ← match TaskStatus.fromDb? rawStatus with
    | .some s => pure s
    | .none => throw <| IO.userError s!"DB corruption: unknown status '{rawStatus}'"

  return { id, title, description, priority, status, createdAt, updatedAt }

/-- List tasks, optionally filtered by `TaskStatus`. -/
def listTasks (db : Database) (statusFilter : Option TaskStatus := none) : IO (List Task) :=
  match statusFilter with
  | none =>
    db.query
      "SELECT id, title, description, priority, status, created_at, updated_at
       FROM tasks
       ORDER BY id DESC"
      []
      decodeTaskRow
  | some st =>
    db.query
      "SELECT id, title, description, priority, status, created_at, updated_at
       FROM tasks
       WHERE status = ?
       ORDER BY id DESC"
      [.text st.toDb]
      decodeTaskRow

/-- Find a single task by a proof-carrying `PositiveId`. -/
def findTask (db : Database) (id : PositiveId) : IO (Option Task) :=
  db.queryOne
    "SELECT id, title, description, priority, status, created_at, updated_at
     FROM tasks
     WHERE id = ?"
    [.int id.val]
    decodeTaskRow

/--
Insert a new task into SQLite.
Notice the signature: `input : ValidCreateTask` enforces at compile time that
`TitleSpec`, `DescriptionSpec`, and `PrioritySpec` have all been proved before insertion.
-/
def createTask (db : Database) (input : ValidCreateTask) : IO Task := do
  let rowId ← db.insert
    "INSERT INTO tasks (title, description, priority, status) VALUES (?, ?, ?, 'todo')"
    [.text input.title.val, .text input.description.val, .int input.priority.val]
  let pid ← match validateId rowId with
    | .ok v => pure v
    | .error _ => throw <| IO.userError s!"SQLite returned unexpected rowid {rowId}"
  match ← findTask db pid with
  | some task => return task
  | none => throw <| IO.userError s!"Failed to reload inserted task {rowId}"

/--
Update a task's title, description, and priority.
Requires proof-carrying `PositiveId` and `ValidUpdateTask`.
Returns `none` if no task exists with that ID.
-/
def updateTask (db : Database) (id : PositiveId) (input : ValidUpdateTask) : IO (Option Task) := do
  let changed ← db.execute
    "UPDATE tasks
     SET title = ?, description = ?, priority = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
     WHERE id = ?"
    [.text input.title.val, .text input.description.val, .int input.priority.val, .int id.val]
  if changed == 0 then
    return none
  else
    findTask db id

/--
Transition a task's status using a proof-carrying `ValidTransition current.status`.
It is a **compile-time type error** to call this function with an unverified transition
(e.g. `.todo → .done` cannot even be constructed without a proof of `CanTransition .todo .done`,
which `App.Proofs.todo_cannot_skip_to_done` proves does not exist!).
-/
def transitionTaskStatus (db : Database) (current : Task)
    (transition : ValidTransition current.status) : IO (Option Task) := do
  let changed ← db.execute
    "UPDATE tasks
     SET status = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%SZ', 'now')
     WHERE id = ?"
    [.text transition.toSt.toDb, .int current.id.val]
  if changed == 0 then
    return none
  else
    findTask db current.id

/-- Delete a task by `PositiveId`. Returns `true` if a row was deleted. -/
def deleteTask (db : Database) (id : PositiveId) : IO Bool := do
  let changed ← db.execute "DELETE FROM tasks WHERE id = ?" [.int id.val]
  return changed > 0

end App.Repository
