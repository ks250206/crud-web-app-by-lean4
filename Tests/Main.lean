import Std.Http.Test.Helpers
import App

open App
open App.Sqlite
open App.Repository
open App.Http

private def assertTrue (name : String) (cond : Bool) : IO Unit := do
  if !cond then
    throw <| IO.userError s!"FAIL [{name}]"
  IO.println s!"  PASS: {name}"

private def testValidation : IO Unit := do
  IO.println "=== 1. Proof-Carrying Validation Tests ==="

  -- Title: valid with trimming
  match validateTitle "  Lean 4 で証明する  " with
  | .ok vt =>
    assertTrue "title trimmed" (vt.val == "Lean 4 で証明する")
  | .error e =>
    throw <| IO.userError s!"unexpected error: {repr e}"

  -- Title: empty / whitespace-only
  match validateTitle "   " with
  | .error errs =>
    assertTrue "empty title rejected with TITLE_EMPTY" (errs.any (·.code == "TITLE_EMPTY"))
  | .ok _ =>
    throw <| IO.userError "expected error for whitespace-only title"

  -- Title: too long (101 chars)
  let longTitle := String.ofList (List.replicate 101 'a')
  match validateTitle longTitle with
  | .error errs =>
    assertTrue "101-char title rejected with TITLE_TOO_LONG" (errs.any (·.code == "TITLE_TOO_LONG"))
  | .ok _ =>
    throw <| IO.userError "expected error for 101-char title"

  -- Title: control character
  match validateTitle "hello\nworld" with
  | .error errs =>
    assertTrue "newline in title rejected with TITLE_CONTROL_CHAR" (errs.any (·.code == "TITLE_CONTROL_CHAR"))
  | .ok _ =>
    throw <| IO.userError "expected error for control char in title"

  -- Priority bounds (1..5)
  assertTrue "priority 0 rejected" (!(validatePriority 0).isOk)
  assertTrue "priority 1 accepted" ((validatePriority 1).isOk)
  assertTrue "priority 5 accepted" ((validatePriority 5).isOk)
  assertTrue "priority 6 rejected" (!(validatePriority 6).isOk)

  -- Description length (500 vs 501)
  let desc500 := String.ofList (List.replicate 500 'x')
  let desc501 := String.ofList (List.replicate 501 'x')
  assertTrue "500-char description accepted" ((validateDescription desc500).isOk)
  assertTrue "501-char description rejected" (!(validateDescription desc501).isOk)

  -- Multi-field error aggregation
  match validateCreateTask { title := "", description := desc501, priority := 9 } with
  | .error errs =>
    assertTrue "aggregates all 3 field errors" (errs.length == 3)
  | .ok _ =>
    throw <| IO.userError "expected aggregated validation errors"

  -- State transitions (CanTransition)
  assertTrue "todo -> inProgress valid" ((validateTransition .todo .inProgress).isOk)
  assertTrue "todo -> done rejected (proven forbidden)" (!(validateTransition .todo .done).isOk)
  assertTrue "inProgress -> done valid" ((validateTransition .inProgress .done).isOk)
  assertTrue "done -> todo valid" ((validateTransition .done .todo).isOk)
  assertTrue "done -> inProgress rejected" (!(validateTransition .done .inProgress).isOk)
  assertTrue "todo -> todo self-transition rejected" (!(validateTransition .todo .todo).isOk)

private def testSqliteCrud : IO Unit := do
  IO.println "=== 2. SQLite CRUD Repository Tests ==="
  let db ← Database.openFile ":memory:"
  try
    initSchema db

    -- Create
    let v1 ← match validateCreateTask { title := "最初のタスク", description := "SQLite永続化テスト", priority := 2 } with
      | .ok v => pure v
      | .error e => throw <| IO.userError s!"validation failed: {repr e}"
    let t1 ← createTask db v1
    assertTrue "created task id == 1" (t1.id.val == 1)
    assertTrue "created task status == todo" (t1.status == .todo)
    assertTrue "created task priority == 2" (t1.priority.val == 2)

    -- Read list & single
    let all1 ← listTasks db none
    assertTrue "listTasks returns 1 task" (all1.length == 1)
    let found ← findTask db t1.id
    assertTrue "findTask returns task" (found.isSome)

    -- Update
    let updInput ← match validateUpdateTask { title := "更新後のタスク", description := "詳細を更新", priority := 5 } with
      | .ok v => pure v
      | .error e => throw <| IO.userError s!"validation failed: {repr e}"
    let some t1Updated ← updateTask db t1.id updInput
      | throw <| IO.userError "updateTask returned none"
    assertTrue "updated title persisted" (t1Updated.title.val == "更新後のタスク")
    assertTrue "updated priority persisted" (t1Updated.priority.val == 5)

    -- Status transition with proof witness: todo -> inProgress -> done
    let tr1 ← match validateTransition t1Updated.status .inProgress with
      | .ok tr => pure tr
      | .error e => throw <| IO.userError s!"transition failed: {repr e}"
    let some t1InProg ← transitionTaskStatus db t1Updated tr1
      | throw <| IO.userError "transitionTaskStatus returned none"
    assertTrue "status transitioned to in_progress" (t1InProg.status == .inProgress)

    let filteredInProg ← listTasks db (some .inProgress)
    let filteredTodo ← listTasks db (some .todo)
    assertTrue "filter in_progress has 1 task" (filteredInProg.length == 1)
    assertTrue "filter todo has 0 tasks" (filteredTodo.length == 0)

    let tr2 ← match validateTransition t1InProg.status .done with
      | .ok tr => pure tr
      | .error e => throw <| IO.userError s!"transition failed: {repr e}"
    let some t1Done ← transitionTaskStatus db t1InProg tr2
      | throw <| IO.userError "transitionTaskStatus returned none"
    assertTrue "status transitioned to done" (t1Done.status == .done)

    -- Delete
    let deleted ← deleteTask db t1.id
    assertTrue "deleteTask returns true" deleted
    let deletedAgain ← deleteTask db t1.id
    assertTrue "second deleteTask returns false" (!deletedAgain)
    let afterDel ← listTasks db none
    assertTrue "listTasks is empty after delete" (afterDel.isEmpty)
  finally
    db.close

private def testHttpEndpoints : IO Unit := do
  IO.println "=== 3. HTTP End-to-End Tests (Std.Http Mock) ==="
  let db ← Database.openFile ":memory:"
  try
    initSchema db
    let handler : Std.Http.Internal.Test.TestHandler := fun req => routeRequest db req

    -- GET /
    Std.Http.Internal.Test.checkClose "GET /"
      "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"
      handler
      fun resp => do
        Std.Http.Internal.Test.assertStatus resp "HTTP/1.1 200"
        Std.Http.Internal.Test.assertContains resp "Lean 4 × SQLite"
    IO.println "  PASS: GET / returns HTML UI"

    -- POST /api/tasks (invalid input -> 422)
    let badBody := "{\"title\":\"  \",\"priority\":9}"
    Std.Http.Internal.Test.checkClose "POST /api/tasks invalid"
      s!"POST /api/tasks HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: {badBody.toUTF8.size}\r\n\r\n{badBody}"
      handler
      fun resp => do
        Std.Http.Internal.Test.assertStatus resp "HTTP/1.1 422"
        Std.Http.Internal.Test.assertContains resp "TITLE_EMPTY"
        Std.Http.Internal.Test.assertContains resp "PRIORITY_OUT_OF_RANGE"
    IO.println "  PASS: POST /api/tasks rejects invalid payload with 422"

    -- POST /api/tasks (valid input -> 201)
    let okBody := "{\"title\":\"Write proofs\",\"description\":\"Zero sorry\",\"priority\":4}"
    Std.Http.Internal.Test.checkClose "POST /api/tasks valid"
      s!"POST /api/tasks HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: {okBody.toUTF8.size}\r\n\r\n{okBody}"
      handler
      fun resp => do
        Std.Http.Internal.Test.assertStatus resp "HTTP/1.1 201"
        Std.Http.Internal.Test.assertContains resp "Write proofs"
    IO.println "  PASS: POST /api/tasks creates task with 201"

    -- PATCH /api/tasks/1/status (illegal todo -> done -> 422)
    let badTr := "{\"status\":\"done\"}"
    Std.Http.Internal.Test.checkClose "PATCH illegal todo->done"
      s!"PATCH /api/tasks/1/status HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: {badTr.toUTF8.size}\r\n\r\n{badTr}"
      handler
      fun resp => do
        Std.Http.Internal.Test.assertStatus resp "HTTP/1.1 422"
        Std.Http.Internal.Test.assertContains resp "INVALID_STATUS_TRANSITION"
    IO.println "  PASS: PATCH /api/tasks/1/status rejects todo->done with 422"

    -- PATCH /api/tasks/1/status (valid todo -> in_progress -> 200)
    let okTr := "{\"status\":\"in_progress\"}"
    Std.Http.Internal.Test.checkClose "PATCH valid todo->in_progress"
      s!"PATCH /api/tasks/1/status HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: {okTr.toUTF8.size}\r\n\r\n{okTr}"
      handler
      fun resp => do
        Std.Http.Internal.Test.assertStatus resp "HTTP/1.1 200"
        Std.Http.Internal.Test.assertContains resp "\"status\":\"in_progress\""
    IO.println "  PASS: PATCH /api/tasks/1/status accepts todo->in_progress with 200"

    -- DELETE /api/tasks/1 -> 200
    Std.Http.Internal.Test.checkClose "DELETE /api/tasks/1"
      "DELETE /api/tasks/1 HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"
      handler
      fun resp => do
        Std.Http.Internal.Test.assertStatus resp "HTTP/1.1 200"
        Std.Http.Internal.Test.assertContains resp "\"deleted\":true"
    IO.println "  PASS: DELETE /api/tasks/1 deletes task with 200"
  finally
    db.close

def main : IO Unit := do
  testValidation
  testSqliteCrud
  testHttpEndpoints
  IO.println "\nAll tests passed!"
