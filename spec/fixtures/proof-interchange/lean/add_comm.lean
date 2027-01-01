import Mathlib

namespace Demo

/-- Addition on Nat commutes. -/
theorem add_comm (a b : Nat) : a + b = b + a := by
  induction a with
  | zero => simp
  | succ a ih => simp [ih]

end Demo
