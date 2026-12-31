theorem and_comm (p q : Prop) : p ∧ q ↔ q ∧ p := by
  constructor <;> intro h <;> exact ⟨h.2, h.1⟩

theorem forall_imp (P : Nat → Prop) (n : Nat) :
    (∀ m : Nat, P m) → P n := by
  intro h
  exact h n
