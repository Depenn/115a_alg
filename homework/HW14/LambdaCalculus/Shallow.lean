/-!
# Part 1: Shallow embedding (λ-terms are Lean functions)

Lean's `fun x => b` *is* λx.b, and Lean's definitional unfolding includes β-reduction.
So a Church encoding can be written straight into Lean, and `rfl` checks a reduction.

This file goes one step further than "run a few examples". Section 4 proves that the Church
operations are correct **for all** natural numbers:
`toNat (cadd (church m) (church n)) = m + n`, and the same for `*`, `^` and predecessor.
-/

namespace HW14.Shallow

/-! ## 1. Combinators -/

/-- I = λx. x -/
def I {α : Type} : α → α := fun x => x
/-- K = λx y. x -/
def K {α β : Type} : α → β → α := fun x _ => x
/-- S = λx y z. x z (y z) -/
def S {α β γ : Type} : (α → β → γ) → (α → β) → α → γ := fun x y z => x z (y z)
/-- B = λx y z. x (y z)   (function composition) -/
def B {α β γ : Type} : (β → γ) → (α → β) → α → γ := fun x y z => x (y z)
/-- C = λx y z. x z y     (swap arguments) -/
def C {α β γ : Type} : (α → β → γ) → β → α → γ := fun x y z => x z y

-- Each reduction rule is a definitional equality, so `rfl` proves it.
theorem I_red {α : Type} (x : α) : I x = x := rfl
theorem K_red {α β : Type} (x : α) (y : β) : K x y = x := rfl
theorem S_red {α β γ : Type} (x : α → β → γ) (y : α → β) (z : α) : S x y z = x z (y z) := rfl
theorem B_red {α β γ : Type} (x : β → γ) (y : α → β) (z : α) : B x y z = x (y z) := rfl
theorem C_red {α β γ : Type} (x : α → β → γ) (y : β) (z : α) : C x y z = x z y := rfl

/-- The classic fact S K K = I: S and K alone can express I. -/
theorem SKK_eq_I {α β : Type} (x : α) : S K (K : α → β → α) x = I x := rfl

/-! ## 2. Church booleans: a boolean picks one of two arguments -/

abbrev CBool (α : Type) := α → α → α

def ctrue  {α : Type} : CBool α := fun t _ => t
def cfalse {α : Type} : CBool α := fun _ f => f
/-- not = λp. p false true -/
def cnot {α : Type} (p : CBool (CBool α)) : CBool α := p cfalse ctrue
/-- and = λp q. p q false -/
def cand {α : Type} (p : CBool (CBool α)) (q : CBool α) : CBool α := p q cfalse
/-- or = λp q. p true q -/
def cor  {α : Type} (p : CBool (CBool α)) (q : CBool α) : CBool α := p ctrue q

def ofBool {α : Type} : Bool → CBool α
  | true => ctrue
  | false => cfalse
def toBool (b : CBool Bool) : Bool := b true false

-- The whole truth table, checked by the kernel (not just printed):
theorem cnot_correct (a : Bool) : toBool (cnot (ofBool a)) = !a := by
  cases a <;> rfl
theorem cand_correct (a b : Bool) : toBool (cand (ofBool a) (ofBool b)) = (a && b) := by
  cases a <;> cases b <;> rfl
theorem cor_correct (a b : Bool) : toBool (cor (ofBool a) (ofBool b)) = (a || b) := by
  cases a <;> cases b <;> rfl

/-! ## 3. Church numerals: n = λf x. fⁿ x -/

abbrev Ch (α : Type) := (α → α) → α → α

def c0 {α : Type} : Ch α := fun _ x => x
/-- succ = λn f x. f (n f x) -/
def csucc {α : Type} (n : Ch α) : Ch α := fun f x => f (n f x)
/-- add = λm n f x. m f (n f x) -/
def cadd {α : Type} (m n : Ch α) : Ch α := fun f x => m f (n f x)
/-- mul = λm n f. m (n f) -/
def cmul {α : Type} (m n : Ch α) : Ch α := fun f => m (n f)
/-- exp = λm n. n m. In a typed language, `n` must live one type level higher: `Ch (α → α)`. -/
def cexp {α : Type} (m : Ch α) (n : Ch (α → α)) : Ch α := n m

/-- Church pairs, needed for the predecessor. -/
abbrev CPair (β : Type) := (β → β → β) → β
def cpair {β : Type} (a b : β) : CPair β := fun g => g a b
def cfst {β : Type} (p : CPair β) : β := p (fun a _ => a)
def csnd {β : Type} (p : CPair β) : β := p (fun _ b => b)

/-- One step of Kleene's predecessor trick: (a, b) ↦ (b, b + 1). -/
def pstep {α : Type} (p : CPair (Ch α)) : CPair (Ch α) := cpair (csnd p) (csucc (csnd p))
/-- pred n = fst (n step (0, 0)). After n steps the pair is (n - 1, n). -/
def cpred {α : Type} (n : Ch (CPair (Ch α))) : Ch α := cfst (n pstep (cpair c0 c0))

/-- The Church numeral of a Lean natural number: 0, succ 0, succ (succ 0), … -/
def church {α : Type} : Nat → Ch α
  | 0 => c0
  | n + 1 => csucc (church n)

/-- Read a Church numeral back by applying it to `Nat.succ` and `0`. -/
def toNat (n : Ch Nat) : Nat := n Nat.succ 0

#eval IO.println s!"2 + 3   = {toNat (cadd (church 2) (church 3))}"
#eval IO.println s!"2 * 3   = {toNat (cmul (church 2) (church 3))}"
#eval IO.println s!"2 ^ 10  = {toNat (cexp (church 2) (church 10))}"
#eval IO.println s!"pred 7  = {toNat (cpred (church 7))}"
#eval IO.println s!"pred 0  = {toNat (cpred (church 0))}"
#eval IO.println s!"not true = {toBool (cnot (ofBool true))}"
#eval IO.println s!"fst (pair \"left\" \"right\") = {cfst (cpair "left" "right")}"

/-! ## 4. Proofs for every n

The key idea is a plain Lean function `iter f n x = fⁿ x`. Every Church numeral is
`iter` in disguise (`church_iter`), so each statement about Church arithmetic becomes a
statement about `iter`, and those are proved by induction. -/

/-- `iter f n x` applies `f` to `x` exactly `n` times. -/
def iter {α : Type} (f : α → α) : Nat → α → α
  | 0, x => x
  | n + 1, x => f (iter f n x)

theorem iter_add {α : Type} (f : α → α) (n m : Nat) (x : α) :
    iter f (n + m) x = iter f m (iter f n x) := by
  induction m with
  | zero => rfl
  | succ k ih =>
    show f (iter f (n + k) x) = f (iter f k (iter f n x))
    rw [ih]

theorem iter_mul {α : Type} (f : α → α) (n m : Nat) (x : α) :
    iter (iter f n) m x = iter f (n * m) x := by
  induction m with
  | zero => rfl
  | succ k ih =>
    show iter f n (iter (iter f n) k x) = iter f (n * k + n) x
    rw [ih, iter_add]

theorem iter_succ_zero (n : Nat) : iter Nat.succ n 0 = n := by
  induction n with
  | zero => rfl
  | succ k ih =>
    show Nat.succ (iter Nat.succ k 0) = k + 1
    rw [ih]

/-- Every Church numeral really is "apply f n times". -/
theorem church_iter {α : Type} (n : Nat) (f : α → α) (x : α) :
    church n f x = iter f n x := by
  induction n with
  | zero => rfl
  | succ k ih =>
    show f (church k f x) = f (iter f k x)
    rw [ih]

theorem toNat_church (n : Nat) : toNat (church n) = n := by
  show church n Nat.succ 0 = n
  rw [church_iter, iter_succ_zero]

theorem cadd_correct (m n : Nat) : toNat (cadd (church m) (church n)) = m + n := by
  show church m Nat.succ (church n Nat.succ 0) = m + n
  rw [church_iter, church_iter, ← iter_add, iter_succ_zero, Nat.add_comm]

theorem cmul_correct (m n : Nat) : toNat (cmul (church m) (church n)) = m * n := by
  show church m (church n Nat.succ) 0 = m * n
  have h : church n Nat.succ = iter Nat.succ n := funext (church_iter n Nat.succ)
  rw [h, church_iter, iter_mul, iter_succ_zero, Nat.mul_comm]

/-- Applying the numeral m, n times, is the same as applying f m^n times. -/
theorem iter_church_pow {α : Type} (m n : Nat) (f : α → α) (x : α) :
    iter (church m : Ch α) n f x = iter f (m ^ n) x := by
  induction n generalizing x with
  | zero => rfl
  | succ k ih =>
    have h : iter (church m : Ch α) k f = iter f (m ^ k) := funext ih
    show church m (iter (church m : Ch α) k f) x = iter f (m ^ k * m) x
    rw [h, church_iter, iter_mul]

theorem cexp_correct (m n : Nat) : toNat (cexp (church m) (church n)) = m ^ n := by
  show church n (church m : Ch Nat) Nat.succ 0 = m ^ n
  rw [church_iter, iter_church_pow, iter_succ_zero]

/-- After k steps from (0, 0), the pair holds (k - 1, k). -/
theorem pred_aux {α : Type} (f : α → α) (x : α) (k : Nat) :
    cfst (iter pstep k (cpair c0 c0 : CPair (Ch α))) f x = iter f (k - 1) x ∧
    csnd (iter pstep k (cpair c0 c0 : CPair (Ch α))) f x = iter f k x := by
  induction k with
  | zero => exact ⟨rfl, rfl⟩
  | succ k ih =>
    constructor
    · show csnd (iter pstep k (cpair c0 c0 : CPair (Ch α))) f x = iter f k x
      exact ih.2
    · show f (csnd (iter pstep k (cpair c0 c0 : CPair (Ch α))) f x) = f (iter f k x)
      rw [ih.2]

theorem cpred_correct (n : Nat) : toNat (cpred (church n)) = n - 1 := by
  show cfst (church n (pstep (α := Nat)) (cpair c0 c0)) Nat.succ 0 = n - 1
  rw [church_iter, (pred_aux Nat.succ 0 n).1, iter_succ_zero]

/-! ## 5. Where the typed and the untyped calculus differ

* `cexp` and `cpred` need the numeral at a *different* type (`Ch (α → α)`,
  `Ch (CPair (Ch α))`). In the untyped calculus every term can be applied to every term,
  so this question never comes up.
* Self-application `x x`, and therefore the Y combinator and Ω, cannot be written in Lean
  at all: `x : α` would have to satisfy `α = α → β`. `Deep.lean` builds the untyped
  calculus as data, so that Y and Ω can be written there, and it *proves* that `λx. x x`
  has no simple type. -/

#print axioms cadd_correct
#print axioms cexp_correct
#print axioms cpred_correct

end HW14.Shallow
