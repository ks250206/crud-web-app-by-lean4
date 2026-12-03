namespace App

/-- Control character check (ASCII 0x00..0x1F and 0x7F). -/
def isControlChar (c : Char) : Bool :=
  c.val < 0x20 || c.val == 0x7f

/-- Normalize user-supplied text by trimming leading/trailing whitespace. -/
def normalizeText (s : String) : String :=
  s.trimAscii.toString

/-- Formal specification for a valid task title. -/
def TitleSpec (s : String) : Prop :=
  1 ≤ s.length ∧ s.length ≤ 100 ∧ ∀ c ∈ s.toList, isControlChar c = false

/-- Formal specification for a valid task description. -/
def DescriptionSpec (s : String) : Prop :=
  s.length ≤ 500

/-- Formal specification for a valid priority (matches SQLite CHECK 1..5). -/
def PrioritySpec (n : Nat) : Prop :=
  1 ≤ n ∧ n ≤ 5

/-- Formal specification for a positive database row identifier. -/
def PositiveIdSpec (n : Nat) : Prop :=
  0 < n

/-- Proof-carrying task title. Cannot be constructed without proving `TitleSpec`. -/
structure ValidTitle where
  val : String
  hSpec : TitleSpec val

/-- Proof-carrying task description. -/
structure ValidDescription where
  val : String
  hSpec : DescriptionSpec val

/-- Proof-carrying priority in `[1, 5]`. -/
structure ValidPriority where
  val : Nat
  hSpec : PrioritySpec val

/-- Proof-carrying positive database ID (`> 0`). -/
structure PositiveId where
  val : Nat
  hPos : PositiveIdSpec val

/-- Task workflow status. -/
inductive TaskStatus where
  | todo
  | inProgress
  | done
  deriving DecidableEq, Repr, BEq, Inhabited

namespace TaskStatus

/-- Canonical DB / API representation. -/
def toDb : TaskStatus → String
  | .todo => "todo"
  | .inProgress => "in_progress"
  | .done => "done"

/-- Parse canonical DB / API string into `TaskStatus`. -/
def fromDb? : String → Option TaskStatus
  | "todo" => some .todo
  | "in_progress" => some .inProgress
  | "done" => some .done
  | _ => none

/-- Human-readable Japanese label. -/
def label : TaskStatus → String
  | .todo => "未着手"
  | .inProgress => "進行中"
  | .done => "完了"

/-- List of valid successor states (proved exact in `App/Proofs.lean`). -/
def allowedNext : TaskStatus → List TaskStatus
  | .todo => [.inProgress]
  | .inProgress => [.done, .todo]
  | .done => [.todo]

end TaskStatus

/--
Formal state-machine transition relation for task statuses.
Notice that `.todo → .done` is intentionally forbidden: a task must pass through `.inProgress`.
Self-transitions (`s → s`) are also forbidden.
-/
inductive CanTransition : TaskStatus → TaskStatus → Prop where
  | todoToInProgress : CanTransition .todo .inProgress
  | inProgressToDone : CanTransition .inProgress .done
  | inProgressToTodo : CanTransition .inProgress .todo
  | doneToTodo       : CanTransition .done .todo

instance decCanTransition (s₁ s₂ : TaskStatus) : Decidable (CanTransition s₁ s₂) :=
  match s₁, s₂ with
  | .todo, .inProgress => isTrue .todoToInProgress
  | .inProgress, .done => isTrue .inProgressToDone
  | .inProgress, .todo => isTrue .inProgressToTodo
  | .done, .todo       => isTrue .doneToTodo
  | .todo, .todo       => isFalse (fun h => nomatch h)
  | .todo, .done       => isFalse (fun h => nomatch h)
  | .inProgress, .inProgress => isFalse (fun h => nomatch h)
  | .done, .inProgress => isFalse (fun h => nomatch h)
  | .done, .done       => isFalse (fun h => nomatch h)

/-- Proof-carrying state transition witness from `fromSt` to `toSt`. -/
structure ValidTransition (fromSt : TaskStatus) where
  toSt : TaskStatus
  hValid : CanTransition fromSt toSt

/-- Structured validation error returned to API clients and UI. -/
structure ValidationError where
  field : String
  code : String
  message : String
  deriving Repr, BEq, Inhabited

/-- Raw untrusted payload for creating a task. -/
structure RawCreateTask where
  title : String
  description : String := ""
  priority : Nat := 3
  deriving Repr, BEq

/-- Raw untrusted payload for updating a task. -/
structure RawUpdateTask where
  title : String
  description : String := ""
  priority : Nat := 3
  deriving Repr, BEq

/--
Proof-carrying validated payload for creating a task.
The SQLite repository layer ONLY accepts this type (never raw strings/nats).
-/
structure ValidCreateTask where
  title : ValidTitle
  description : ValidDescription
  priority : ValidPriority

/--
Proof-carrying validated payload for updating a task.
The SQLite repository layer ONLY accepts this type.
-/
structure ValidUpdateTask where
  title : ValidTitle
  description : ValidDescription
  priority : ValidPriority

/-- Persisted Task entity whose fields all carry formal invariants. -/
structure Task where
  id : PositiveId
  title : ValidTitle
  description : ValidDescription
  priority : ValidPriority
  status : TaskStatus
  createdAt : String
  updatedAt : String

end App
