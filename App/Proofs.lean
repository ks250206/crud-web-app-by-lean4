import App.Validation

namespace App.Proofs

/-!
# Machine-Checked Validation & State-Machine Proofs

Every theorem in this module is checked by Lean 4's kernel with **zero `sorry`**.
These proofs establish:
1. **Soundness & Completeness** of every validator against its formal `Prop` specification.
2. **Non-empty error reporting** whenever validation rejects an input.
3. **Lossless DB serialization** (round-trip & injectivity) for `TaskStatus`.
4. **State-machine safety & liveness** for `CanTransition` (irreflexivity, forbidden jumps,
   exact correspondence with `allowedNext`, deadlock-freedom, and reachability of `.done`).
-/

/-! ## 1. Title validation soundness & completeness -/

theorem validateTitle_sound {raw : String} {vt : ValidTitle}
    (h : validateTitle raw = .ok vt) :
    vt.val = normalizeText raw ∧ TitleSpec vt.val := by
  have hSpec := vt.hSpec
  unfold validateTitle at h
  dsimp only at h
  split at h
  · split at h
    · split at h
      · cases h
        exact ⟨rfl, hSpec⟩
      · cases h
    · cases h
  · cases h

theorem validateTitle_complete {raw : String}
    (hSpec : TitleSpec (normalizeText raw)) :
    ∃ vt : ValidTitle, validateTitle raw = .ok vt ∧ vt.val = normalizeText raw := by
  rcases hSpec with ⟨hMin, hMax, hCtrl⟩
  have hBool : noControlChars (normalizeText raw) = true :=
    (noControlChars_eq_true_iff (normalizeText raw)).mpr hCtrl
  refine ⟨{ val := normalizeText raw, hSpec := ⟨hMin, hMax, hCtrl⟩ }, ?_, rfl⟩
  unfold validateTitle
  simp [hMin, hMax, hBool]

theorem validateTitle_iff (raw : String) :
    (∃ vt : ValidTitle, validateTitle raw = .ok vt) ↔ TitleSpec (normalizeText raw) := by
  constructor
  · rintro ⟨vt, h⟩
    have ⟨hEq, hSpec⟩ := validateTitle_sound h
    simpa [hEq] using hSpec
  · intro hSpec
    obtain ⟨vt, hOk, _⟩ := validateTitle_complete hSpec
    exact ⟨vt, hOk⟩

theorem validateTitle_error_nonempty {raw : String} {errs : List ValidationError}
    (h : validateTitle raw = .error errs) : errs ≠ [] := by
  unfold validateTitle at h
  dsimp only at h
  split at h
  · split at h
    · split at h
      · cases h
      · cases h
        simp
    · cases h
      simp
  · cases h
    simp

/-! ## 2. Description validation soundness & completeness -/

theorem validateDescription_sound {raw : String} {vd : ValidDescription}
    (h : validateDescription raw = .ok vd) :
    vd.val = normalizeText raw ∧ DescriptionSpec vd.val := by
  have hSpec := vd.hSpec
  unfold validateDescription at h
  dsimp only at h
  split at h
  · cases h
    exact ⟨rfl, hSpec⟩
  · cases h

theorem validateDescription_complete {raw : String}
    (hSpec : DescriptionSpec (normalizeText raw)) :
    ∃ vd : ValidDescription, validateDescription raw = .ok vd ∧ vd.val = normalizeText raw := by
  have hLen : (normalizeText raw).length ≤ 500 := hSpec
  refine ⟨{ val := normalizeText raw, hSpec := hSpec }, ?_, rfl⟩
  unfold validateDescription
  simp [hLen]

theorem validateDescription_iff (raw : String) :
    (∃ vd : ValidDescription, validateDescription raw = .ok vd) ↔
      DescriptionSpec (normalizeText raw) := by
  constructor
  · rintro ⟨vd, h⟩
    have ⟨hEq, hSpec⟩ := validateDescription_sound h
    simpa [hEq] using hSpec
  · intro hSpec
    obtain ⟨vd, hOk, _⟩ := validateDescription_complete hSpec
    exact ⟨vd, hOk⟩

/-! ## 3. Priority validation soundness & completeness -/

theorem validatePriority_sound {n : Nat} {vp : ValidPriority}
    (h : validatePriority n = .ok vp) :
    vp.val = n ∧ PrioritySpec n := by
  have hSpec := vp.hSpec
  unfold validatePriority at h
  split at h
  · split at h
    · cases h
      exact ⟨rfl, hSpec⟩
    · cases h
  · cases h

theorem validatePriority_complete {n : Nat} (hSpec : PrioritySpec n) :
    ∃ vp : ValidPriority, validatePriority n = .ok vp ∧ vp.val = n := by
  rcases hSpec with ⟨hLow, hHigh⟩
  refine ⟨{ val := n, hSpec := ⟨hLow, hHigh⟩ }, ?_, rfl⟩
  unfold validatePriority
  simp [hLow, hHigh]

theorem validatePriority_iff (n : Nat) :
    (∃ vp : ValidPriority, validatePriority n = .ok vp) ↔ PrioritySpec n := by
  constructor
  · rintro ⟨vp, h⟩
    exact (validatePriority_sound h).2
  · intro hSpec
    obtain ⟨vp, hOk, _⟩ := validatePriority_complete hSpec
    exact ⟨vp, hOk⟩

/-! ## 4. ID validation soundness & completeness -/

theorem validateId_iff (n : Nat) :
    (∃ pid : PositiveId, validateId n = .ok pid) ↔ PositiveIdSpec n := by
  constructor
  · rintro ⟨pid, h⟩
    have hPos := pid.hPos
    unfold validateId at h
    split at h
    · cases h; exact hPos
    · cases h
  · intro hPos
    have hGt : 0 < n := hPos
    refine ⟨{ val := n, hPos := hPos }, ?_⟩
    unfold validateId
    simp [hGt]

/-! ## 5. Composite payload validation -/

theorem validateCreateTask_sound {raw : RawCreateTask} {v : ValidCreateTask}
    (h : validateCreateTask raw = .ok v) :
    TitleSpec (normalizeText raw.title) ∧
    DescriptionSpec (normalizeText raw.description) ∧
    PrioritySpec raw.priority := by
  unfold validateCreateTask at h
  cases ht : validateTitle raw.title with
  | error e => simp [ht] at h
  | ok t =>
    cases hd : validateDescription raw.description with
    | error e => simp [ht, hd] at h
    | ok d =>
      cases hp : validatePriority raw.priority with
      | error e => simp [ht, hd, hp] at h
      | ok p =>
        have ht' := validateTitle_sound ht
        have hd' := validateDescription_sound hd
        have hp' := validatePriority_sound hp
        exact ⟨by simpa [ht'.1] using ht'.2, by simpa [hd'.1] using hd'.2, hp'.2⟩

theorem validateCreateTask_complete {raw : RawCreateTask}
    (ht : TitleSpec (normalizeText raw.title))
    (hd : DescriptionSpec (normalizeText raw.description))
    (hp : PrioritySpec raw.priority) :
    ∃ v : ValidCreateTask, validateCreateTask raw = .ok v := by
  obtain ⟨t, htOk, _⟩ := validateTitle_complete ht
  obtain ⟨d, hdOk, _⟩ := validateDescription_complete hd
  obtain ⟨p, hpOk, _⟩ := validatePriority_complete hp
  refine ⟨{ title := t, description := d, priority := p }, ?_⟩
  simp [validateCreateTask, htOk, hdOk, hpOk]

/-! ## 6. TaskStatus DB serialization round-trip & injectivity -/

theorem status_db_roundtrip (s : TaskStatus) :
    TaskStatus.fromDb? s.toDb = some s := by
  cases s <;> rfl

theorem status_db_injective {s₁ s₂ : TaskStatus} (h : s₁.toDb = s₂.toDb) : s₁ = s₂ := by
  have h1 := status_db_roundtrip s₁
  have h2 := status_db_roundtrip s₂
  rw [h] at h1
  rw [h1] at h2
  exact Option.some.inj h2

/-! ## 7. State-machine (`CanTransition`) safety & liveness proofs -/

theorem validateTransition_iff (fromSt toSt : TaskStatus) :
    (∃ vt : ValidTransition fromSt, validateTransition fromSt toSt = .ok vt ∧ vt.toSt = toSt) ↔
      CanTransition fromSt toSt := by
  constructor
  · rintro ⟨vt, h, hEq⟩
    have hValid := vt.hValid
    unfold validateTransition at h
    split at h
    · cases h; exact hValid
    · cases h
  · intro hCan
    refine ⟨{ toSt := toSt, hValid := hCan }, ?_, rfl⟩
    unfold validateTransition
    simp [hCan]

/-- No status may transition to itself (irreflexivity). -/
theorem transition_irrefl (s : TaskStatus) : ¬ CanTransition s s := by
  cases s <;> intro h <;> cases h

/-- A `.todo` task cannot jump directly to `.done` without passing through `.inProgress`. -/
theorem todo_cannot_skip_to_done : ¬ CanTransition .todo .done := by
  intro h
  cases h

/-- A `.done` task cannot jump directly back to `.inProgress` (must be reopened as `.todo` first). -/
theorem done_cannot_skip_to_inProgress : ¬ CanTransition .done .inProgress := by
  intro h
  cases h

/-- The UI/API helper `allowedNext` matches the formal `CanTransition` relation exactly. -/
theorem allowedNext_iff_canTransition (s₁ s₂ : TaskStatus) :
    s₂ ∈ s₁.allowedNext ↔ CanTransition s₁ s₂ := by
  cases s₁ <;> cases s₂ <;> simp [TaskStatus.allowedNext] <;>
    first
    | constructor
    | (intro h; cases h)

/-- Deadlock-freedom: every task status has at least one valid next status. -/
theorem every_status_has_next (s : TaskStatus) : ∃ s', CanTransition s s' := by
  cases s with
  | todo => exact ⟨.inProgress, .todoToInProgress⟩
  | inProgress => exact ⟨.done, .inProgressToDone⟩
  | done => exact ⟨.todo, .doneToTodo⟩

/-- Reachability: every task status can reach `.done` in at most 2 valid transitions. -/
theorem can_reach_done_in_two_steps (s : TaskStatus) :
    s = .done ∨ CanTransition s .done ∨ ∃ mid, CanTransition s mid ∧ CanTransition mid .done := by
  cases s with
  | todo => exact .inr (.inr ⟨.inProgress, .todoToInProgress, .inProgressToDone⟩)
  | inProgress => exact .inr (.inl .inProgressToDone)
  | done => exact .inl rfl

end App.Proofs
