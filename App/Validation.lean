import App.Domain

namespace App

/-- Check that a string contains no ASCII control characters (with decidable proposition). -/
def noControlChars (s : String) : Bool :=
  s.toList.all (fun c => !isControlChar c)

theorem noControlChars_eq_true_iff (s : String) :
    noControlChars s = true ↔ ∀ c ∈ s.toList, isControlChar c = false := by
  unfold noControlChars
  simp [List.all_eq_true]

/--
Certified validator for task titles.
Normalizes whitespace and constructs a proof of `TitleSpec` on success,
or returns all violated constraints as structured `ValidationError`s.
-/
def validateTitle (raw : String) : Except (List ValidationError) ValidTitle :=
  let s := normalizeText raw
  let e1 : List ValidationError :=
    if 1 ≤ s.length then []
    else [{ field := "title", code := "TITLE_EMPTY", message := "タイトルは1文字以上で入力してください。" }]
  let e2 : List ValidationError :=
    if s.length ≤ 100 then []
    else [{ field := "title", code := "TITLE_TOO_LONG", message := s!"タイトルは100文字以内で入力してください（現在 {s.length} 文字）。" }]
  let e3 : List ValidationError :=
    if noControlChars s then []
    else [{ field := "title", code := "TITLE_CONTROL_CHAR", message := "タイトルに改行や制御文字は使用できません。" }]
  if hMin : 1 ≤ s.length then
    if hMax : s.length ≤ 100 then
      if hCtrl : noControlChars s = true then
        .ok {
          val := s
          hSpec := ⟨hMin, hMax, (noControlChars_eq_true_iff s).mp hCtrl⟩
        }
      else
        .error (e1 ++ e2 ++ e3)
    else
      .error (e1 ++ e2 ++ e3)
  else
    .error (e1 ++ e2 ++ e3)

/--
Certified validator for task descriptions.
Normalizes surrounding whitespace and constructs a proof of `DescriptionSpec`.
-/
def validateDescription (raw : String) : Except (List ValidationError) ValidDescription :=
  let s := normalizeText raw
  if hMax : s.length ≤ 500 then
    .ok { val := s, hSpec := hMax }
  else
    .error [{
      field := "description"
      code := "DESCRIPTION_TOO_LONG"
      message := s!"説明は500文字以内で入力してください（現在 {s.length} 文字）。"
    }]

/--
Certified validator for priority (`1 ≤ n ≤ 5`).
Constructs a proof of `PrioritySpec n` matching the SQLite `CHECK` constraint.
-/
def validatePriority (n : Nat) : Except (List ValidationError) ValidPriority :=
  if hLow : 1 ≤ n then
    if hHigh : n ≤ 5 then
      .ok { val := n, hSpec := ⟨hLow, hHigh⟩ }
    else
      .error [{
        field := "priority"
        code := "PRIORITY_OUT_OF_RANGE"
        message := s!"優先度は1〜5の範囲で指定してください（指定値: {n}）。"
      }]
  else
    .error [{
      field := "priority"
      code := "PRIORITY_OUT_OF_RANGE"
      message := s!"優先度は1〜5の範囲で指定してください（指定値: {n}）。"
    }]

/-- Certified validator for positive numeric IDs (`0 < n`). -/
def validateId (n : Nat) : Except (List ValidationError) PositiveId :=
  if hPos : 0 < n then
    .ok { val := n, hPos := hPos }
  else
    .error [{
      field := "id"
      code := "ID_NOT_POSITIVE"
      message := "IDは1以上の正の整数で指定してください。"
    }]

/-- Parse and validate an ID from a URL path segment. -/
def validateIdString (s : String) : Except (List ValidationError) PositiveId :=
  match s.toNat? with
  | some n => validateId n
  | none =>
    .error [{
      field := "id"
      code := "ID_INVALID_FORMAT"
      message := s!"IDは正の整数で指定してください（指定値: '{s}'）。"
    }]

/-- Validate a status string into `TaskStatus`. -/
def validateStatusString (s : String) : Except (List ValidationError) TaskStatus :=
  match TaskStatus.fromDb? s with
  | some st => .ok st
  | none =>
    .error [{
      field := "status"
      code := "STATUS_INVALID"
      message := s!"ステータスは todo / in_progress / done のいずれかで指定してください（指定値: '{s}'）。"
    }]

/--
Certified validator for task status transitions.
Uses the decidable `CanTransition` inductive relation to construct a proof witness
`CanTransition fromSt toSt`. Disallowed transitions (such as `todo → done` or `s → s`)
cannot produce a witness and are rejected with a descriptive error.
-/
def validateTransition (fromSt toSt : TaskStatus) :
    Except (List ValidationError) (ValidTransition fromSt) :=
  if h : CanTransition fromSt toSt then
    .ok { toSt := toSt, hValid := h }
  else
    let allowed := ", ".intercalate (fromSt.allowedNext.map TaskStatus.toDb)
    .error [{
      field := "status"
      code := "INVALID_STATUS_TRANSITION"
      message := s!"ステータス '{fromSt.toDb}' から '{toSt.toDb}' への遷移は禁止されています（許可された遷移先: {allowed}）。"
    }]

/--
Applicative-style composite validator for creating a task.
Collects errors across all fields so callers receive every violation at once,
and yields a proof-carrying `ValidCreateTask` only when all proofs succeed.
-/
def validateCreateTask (raw : RawCreateTask) : Except (List ValidationError) ValidCreateTask :=
  match validateTitle raw.title, validateDescription raw.description, validatePriority raw.priority with
  | .ok t, .ok d, .ok p =>
    .ok { title := t, description := d, priority := p }
  | rt, rd, rp =>
    let errs :=
      (match rt with | .error e => e | .ok _ => []) ++
      (match rd with | .error e => e | .ok _ => []) ++
      (match rp with | .error e => e | .ok _ => [])
    .error errs

/-- Composite validator for updating a task. -/
def validateUpdateTask (raw : RawUpdateTask) : Except (List ValidationError) ValidUpdateTask :=
  match validateTitle raw.title, validateDescription raw.description, validatePriority raw.priority with
  | .ok t, .ok d, .ok p =>
    .ok { title := t, description := d, priority := p }
  | rt, rd, rp =>
    let errs :=
      (match rt with | .error e => e | .ok _ => []) ++
      (match rd with | .error e => e | .ok _ => []) ++
      (match rp with | .error e => e | .ok _ => [])
    .error errs

end App
