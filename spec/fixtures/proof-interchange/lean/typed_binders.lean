theorem typed_binders {α : Type} [inst : Inhabited α] {{x : Nat}} (h : x = x) :
    x = x := by
  rfl

example (x : Int) : x + 0 = x := by
  simp
