import Std.Http.Server
import Lean.Data.Json
import App.Domain
import App.Validation
import App.Repository
import App.Frontend

namespace App.Http

open Std.Http
open Std.Async
open Lean (Json ToJson toJson)
open App.Sqlite

/-! ## JSON Serialization -/

def validationErrorToJson (e : ValidationError) : Json :=
  Json.mkObj [
    ("field", toJson e.field),
    ("code", toJson e.code),
    ("message", toJson e.message)
  ]

def taskToJson (t : Task) : Json :=
  Json.mkObj [
    ("id", toJson t.id.val),
    ("title", toJson t.title.val),
    ("description", toJson t.description.val),
    ("priority", toJson t.priority.val),
    ("status", toJson t.status.toDb),
    ("statusLabel", toJson t.status.label),
    ("allowedNext", toJson (t.status.allowedNext.map TaskStatus.toDb)),
    ("createdAt", toJson t.createdAt),
    ("updatedAt", toJson t.updatedAt)
  ]

def specJson : Json :=
  Json.mkObj [
    ("title", Json.mkObj [("minLength", toJson (1 : Nat)), ("maxLength", toJson (100 : Nat)), ("noControlChars", toJson true)]),
    ("description", Json.mkObj [("maxLength", toJson (500 : Nat))]),
    ("priority", Json.mkObj [("min", toJson (1 : Nat)), ("max", toJson (5 : Nat))]),
    ("transitions", Json.mkObj [
      ("todo", toJson (TaskStatus.todo.allowedNext.map TaskStatus.toDb)),
      ("in_progress", toJson (TaskStatus.inProgress.allowedNext.map TaskStatus.toDb)),
      ("done", toJson (TaskStatus.done.allowedNext.map TaskStatus.toDb))
    ]),
    ("theorems", Json.arr #[
      Json.mkObj [("name", toJson "validateTitle_iff"), ("statement", toJson "(∃ vt, validateTitle raw = .ok vt) ↔ TitleSpec (normalizeText raw)")],
      Json.mkObj [("name", toJson "validateDescription_iff"), ("statement", toJson "(∃ vd, validateDescription raw = .ok vd) ↔ DescriptionSpec (normalizeText raw)")],
      Json.mkObj [("name", toJson "validatePriority_iff"), ("statement", toJson "(∃ vp, validatePriority n = .ok vp) ↔ 1 ≤ n ∧ n ≤ 5")],
      Json.mkObj [("name", toJson "validateTransition_iff"), ("statement", toJson "(∃ vt, validateTransition s₁ s₂ = .ok vt) ↔ CanTransition s₁ s₂")],
      Json.mkObj [("name", toJson "todo_cannot_skip_to_done"), ("statement", toJson "¬ CanTransition .todo .done")],
      Json.mkObj [("name", toJson "transition_irrefl"), ("statement", toJson "∀ s, ¬ CanTransition s s")],
      Json.mkObj [("name", toJson "allowedNext_iff_canTransition"), ("statement", toJson "∀ s₁ s₂, s₂ ∈ s₁.allowedNext ↔ CanTransition s₁ s₂")],
      Json.mkObj [("name", toJson "every_status_has_next"), ("statement", toJson "∀ s, ∃ s', CanTransition s s'")],
      Json.mkObj [("name", toJson "status_db_roundtrip"), ("statement", toJson "∀ s, TaskStatus.fromDb? s.toDb = some s")]
    ])
  ]

/-! ## Request Parsing Helpers -/

def readBodyString (stream : Body.Stream) (maxBytes : Nat := 1024 * 1024) :
    ContextAsync (Except String String) := do
  let mut acc := ByteArray.empty
  for chunk in stream do
    if acc.size + chunk.data.size > maxBytes then
      return .error "リクエストボディが大きすぎます。"
    acc := acc ++ chunk.data
  match String.fromUTF8? acc with
  | some s => return .ok s
  | none => return .error "リクエストボディが有効な UTF-8 ではありません。"

def parseJsonBody (stream : Body.Stream) : ContextAsync (Except String Json) := do
  match ← readBodyString stream with
  | .error msg => return .error msg
  | .ok raw =>
    match Json.parse raw with
    | .ok j => return .ok j
    | .error err => return .error s!"JSON のパースに失敗しました: {err}"

def getOptionalString (j : Json) (key : String) (default : String := "") : Except String String :=
  match j.getObjVal? key with
  | .error _ => .ok default
  | .ok .null => .ok default
  | .ok v =>
    match v.getStr? with
    | .ok s => .ok s
    | .error _ => .error s!"フィールド '{key}' は文字列で指定してください。"

def getOptionalNat (j : Json) (key : String) (default : Nat := 3) : Except String Nat :=
  match j.getObjVal? key with
  | .error _ => .ok default
  | .ok .null => .ok default
  | .ok v =>
    match v.getNat? with
    | .ok n => .ok n
    | .error _ => .error s!"フィールド '{key}' は0以上の整数で指定してください。"

def parseRawCreateTask (j : Json) : Except String RawCreateTask := do
  let title ← getOptionalString j "title" ""
  let description ← getOptionalString j "description" ""
  let priority ← getOptionalNat j "priority" 3
  return { title, description, priority }

def parseRawUpdateTask (j : Json) : Except String RawUpdateTask := do
  let title ← getOptionalString j "title" ""
  let description ← getOptionalString j "description" ""
  let priority ← getOptionalNat j "priority" 3
  return { title, description, priority }

def parseStatusField (j : Json) : Except String String :=
  match j.getObjVal? "status" with
  | .error _ => .error "フィールド 'status' が必要です。"
  | .ok v =>
    match v.getStr? with
    | .ok s => .ok s
    | .error _ => .error "フィールド 'status' は文字列で指定してください。"

/-! ## Response Builders -/

def jsonResponse (status : Status) (body : Json) : Async (Response Body.Any) := do
  let resp ← Response.withStatus status |>.json (body.compress)
  return (resp : Response Body.Any)

def htmlResponse (status : Status) (html : String) : Async (Response Body.Any) := do
  let resp ← Response.withStatus status |>.html html
  return (resp : Response Body.Any)

def errorResponse (status : Status) (message : String) (errors : List ValidationError := []) :
    Async (Response Body.Any) :=
  jsonResponse status <| Json.mkObj [
    ("error", toJson message),
    ("errors", Json.arr (errors.map validationErrorToJson).toArray)
  ]

def validationErrorResponse (errs : List ValidationError) : Async (Response Body.Any) :=
  errorResponse .unprocessableEntity "バリデーションエラーが発生しました。" errs

/-! ## Routing Helpers -/

def pathSegments (target : RequestTarget) : List String :=
  let segs := (target.pathOrRoot.segments.map toString).toList
  segs.filter (· != "")

def queryParam (target : RequestTarget) (key : String) : Option String :=
  match target with
  | .originForm _ (some q) => q.get key
  | .absoluteForm uri => uri.query.bind (·.get key)
  | _ => none

/-! ## HTTP Handlers -/

def handleListTasks (db : Database) (target : RequestTarget) : ContextAsync (Response Body.Any) := do
  let statusFilter? : Except (List ValidationError) (Option TaskStatus) :=
    match queryParam target "status" with
    | none => .ok none
    | some "" => .ok none
    | some raw =>
      match validateStatusString raw with
      | .ok st => .ok (some st)
      | .error errs => .error errs
  match statusFilter? with
  | .error errs => return (← validationErrorResponse errs)
  | .ok filter =>
    let tasks ← Repository.listTasks db filter
    return (← jsonResponse .ok <| Json.mkObj [
      ("tasks", Json.arr (tasks.map taskToJson).toArray)
    ])

def handleGetTask (db : Database) (idStr : String) : ContextAsync (Response Body.Any) := do
  match validateIdString idStr with
  | .error errs => return (← validationErrorResponse errs)
  | .ok pid =>
    match ← Repository.findTask db pid with
    | some task => return (← jsonResponse .ok (taskToJson task))
    | none => return (← errorResponse .notFound s!"タスク #{pid.val} は見つかりませんでした。")

def handleCreateTask (db : Database) (body : Body.Stream) : ContextAsync (Response Body.Any) := do
  match ← parseJsonBody body with
  | .error msg => return (← errorResponse .badRequest msg)
  | .ok j =>
    match parseRawCreateTask j with
    | .error msg => return (← errorResponse .badRequest msg)
    | .ok raw =>
      match validateCreateTask raw with
      | .error errs => return (← validationErrorResponse errs)
      | .ok validated =>
        let created ← Repository.createTask db validated
        return (← jsonResponse .created (taskToJson created))

def handleUpdateTask (db : Database) (idStr : String) (body : Body.Stream) :
    ContextAsync (Response Body.Any) := do
  match validateIdString idStr with
  | .error errs => return (← validationErrorResponse errs)
  | .ok pid =>
    match ← parseJsonBody body with
    | .error msg => return (← errorResponse .badRequest msg)
    | .ok j =>
      match parseRawUpdateTask j with
      | .error msg => return (← errorResponse .badRequest msg)
      | .ok raw =>
        match validateUpdateTask raw with
        | .error errs => return (← validationErrorResponse errs)
        | .ok validated =>
          match ← Repository.updateTask db pid validated with
          | some updated => return (← jsonResponse .ok (taskToJson updated))
          | none => return (← errorResponse .notFound s!"タスク #{pid.val} は見つかりませんでした。")

def handleTransitionStatus (db : Database) (idStr : String) (body : Body.Stream) :
    ContextAsync (Response Body.Any) := do
  match validateIdString idStr with
  | .error errs => return (← validationErrorResponse errs)
  | .ok pid =>
    match ← parseJsonBody body with
    | .error msg => return (← errorResponse .badRequest msg)
    | .ok j =>
      match parseStatusField j with
      | .error msg => return (← errorResponse .badRequest msg)
      | .ok statusStr =>
        match validateStatusString statusStr with
        | .error errs => return (← validationErrorResponse errs)
        | .ok nextStatus =>
          match ← Repository.findTask db pid with
          | none => return (← errorResponse .notFound s!"タスク #{pid.val} は見つかりませんでした。")
          | some current =>
            match validateTransition current.status nextStatus with
            | .error errs => return (← validationErrorResponse errs)
            | .ok transitionProof =>
              match ← Repository.transitionTaskStatus db current transitionProof with
              | some updated => return (← jsonResponse .ok (taskToJson updated))
              | none => return (← errorResponse .notFound s!"タスク #{pid.val} は見つかりませんでした。")

def handleDeleteTask (db : Database) (idStr : String) : ContextAsync (Response Body.Any) := do
  match validateIdString idStr with
  | .error errs => return (← validationErrorResponse errs)
  | .ok pid =>
    let deleted ← Repository.deleteTask db pid
    if deleted then
      return (← jsonResponse .ok <| Json.mkObj [("deleted", toJson true), ("id", toJson pid.val)])
    else
      return (← errorResponse .notFound s!"タスク #{pid.val} は見つかりませんでした。")

/-! ## Router & Std.Http.Server.Handler -/

def routeRequest (db : Database) (req : Request Body.Stream) : ContextAsync (Response Body.Any) := do
  try
    let method := req.line.method
    let segs := pathSegments req.line.uri
    match method, segs with
    | .get, [] =>
      return (← htmlResponse .ok Frontend.indexHtml)
    | .get, ["api", "health"] =>
      return (← jsonResponse .ok <| Json.mkObj [("status", toJson "ok")])
    | .get, ["api", "spec"] =>
      return (← jsonResponse .ok specJson)
    | .get, ["api", "tasks"] =>
      handleListTasks db req.line.uri
    | .post, ["api", "tasks"] =>
      handleCreateTask db req.body
    | .get, ["api", "tasks", idStr] =>
      handleGetTask db idStr
    | .put, ["api", "tasks", idStr] =>
      handleUpdateTask db idStr req.body
    | .patch, ["api", "tasks", idStr, "status"] =>
      handleTransitionStatus db idStr req.body
    | .delete, ["api", "tasks", idStr] =>
      handleDeleteTask db idStr
    | _, _ =>
      return (← errorResponse .notFound "エンドポイントが見つかりません。")
  catch e =>
    return (← errorResponse .internalServerError s!"サーバーエラー: {e}")

structure AppHandler where
  db : Database

instance : Server.Handler AppHandler where
  onRequest self req := routeRequest self.db req
  onFailure _ err := do
    IO.eprintln s!"[HTTP error] {err}"

end App.Http
