/-!
# Part 2: Deep embedding (λ-terms are data)

`Shallow.lean` borrows Lean's own λ. That is elegant, but Lean is *typed*, so Ω, Y and
`x x` cannot be written there. Here the **untyped** λ-calculus is a Lean datatype, and
β-reduction is a Lean function on it. (HW6 built the same thing as a Python interpreter.
The difference is that Lean can also *prove* facts about it.)

Variables use **de Bruijn indices**: `var k` means "the variable bound k λ's further out".
So λx. λy. x is `lam (lam (var 1))`. This way there are no names, so variable capture
cannot happen, and α-equivalent terms are equal as data.
-/

namespace HW14.Deep

inductive Term where
  | var : Nat → Term
  | lam : Term → Term
  | app : Term → Term → Term
  deriving Repr, DecidableEq

open Term

def Term.pretty : Term → String
  | var k => toString k
  | lam t => "λ " ++ t.pretty
  | app t u => "(" ++ t.pretty ++ " " ++ u.pretty ++ ")"

instance : ToString Term := ⟨Term.pretty⟩

/-! ## 1. Substitution and β-reduction -/

/-- Add 1 to every variable that is free at cutoff `c` (needed when a term moves under a λ). -/
def lift (c : Nat) : Term → Term
  | var k => if k < c then var k else var (k + 1)
  | lam t => lam (lift (c + 1) t)
  | app t u => app (lift c t) (lift c u)

/-- `subst j s t`: replace variable `j` in `t` with `s`. Free variables above `j` move down
by one, because the λ that bound `j` disappears. -/
def subst (j : Nat) (s : Term) : Term → Term
  | var k => if k = j then s else if j < k then var (k - 1) else var k
  | lam t => lam (subst (j + 1) (lift 0 s) t)
  | app t u => app (subst j s t) (subst j s u)

/-- One step of **normal-order** reduction (leftmost-outermost redex first).
`none` means the term is already in normal form. -/
def step : Term → Option Term
  | var _ => none
  | lam t =>
    match step t with
    | some t' => some (lam t')
    | none => none
  | app (lam b) u => some (subst 0 u b)   -- β: (λ. b) u  ⟶  b[0 := u]
  | app t u =>                             -- head is not a λ: reduce left, then right
    match step t with
    | some t' => some (app t' u)
    | none =>
      match step u with
      | some u' => some (app t u')
      | none => none

/-- Reduce until a normal form is reached, using at most `fuel` steps.
The untyped calculus can loop forever, so a total Lean function needs a step bound. -/
def normalize : Nat → Term → Option Term
  | 0, _ => none
  | fuel + 1, t =>
    match step t with
    | none => some t
    | some t' => normalize fuel t'

/-- Same as `normalize`, but also returns how many β-steps it took. -/
def run (fuel : Nat) (t : Term) : Option (Term × Nat) := go fuel t 0
where
  go : Nat → Term → Nat → Option (Term × Nat)
    | 0, _, _ => none
    | f + 1, t, n =>
      match step t with
      | none => some (t, n)
      | some t' => go f t' (n + 1)

/-! ## 2. Church encodings as data -/

def I    : Term := lam (var 0)                                   -- λx. x
def K    : Term := lam (lam (var 1))                             -- λx y. x
def tru  : Term := lam (lam (var 1))                             -- λt f. t
def fls  : Term := lam (lam (var 0))                             -- λt f. f
def cnot : Term := lam (app (app (var 0) fls) tru)               -- λp. p false true
def cand : Term := lam (lam (app (app (var 1) (var 0)) (var 1))) -- λp q. p q p
def cor  : Term := lam (lam (app (app (var 1) (var 1)) (var 0))) -- λp q. p p q

/-- The body fⁿ x of the numeral λf x. fⁿ x (f = var 1, x = var 0). -/
def numBody : Nat → Term
  | 0 => var 0
  | n + 1 => app (var 1) (numBody n)

/-- Church numeral n = λf x. fⁿ x -/
def cnum (n : Nat) : Term := lam (lam (numBody n))

def csucc : Term := lam (lam (lam (app (var 1) (app (app (var 2) (var 1)) (var 0)))))
def cplus : Term :=                                      -- λm n f x. m f (n f x)
  lam (lam (lam (lam (app (app (var 3) (var 1)) (app (app (var 2) (var 1)) (var 0))))))
def cmult : Term := lam (lam (lam (app (var 2) (app (var 1) (var 0)))))  -- λm n f. m (n f)
def cpow  : Term := lam (lam (app (var 0) (var 1)))                       -- λm n. n m
/-- pred = λn f x. n (λg h. h (g f)) (λu. x) (λu. u) -/
def cpred : Term :=
  lam (lam (lam (app (app (app (var 2) (lam (lam (app (var 0) (app (var 1) (var 3))))))
    (lam (var 1))) (lam (var 0)))))
def ciszero : Term := lam (app (app (var 0) (lam fls)) tru)  -- λn. n (λ_. false) true

/-- Y = λf. (λx. f (x x)) (λx. f (x x)). It needs self-application, so it exists only here. -/
def Y : Term :=
  lam (app (lam (app (var 1) (app (var 0) (var 0)))) (lam (app (var 1) (app (var 0) (var 0)))))

/-- fact = Y (λr n. iszero n 1 (mult n (r (pred n)))) -/
def cfact : Term :=
  app Y (lam (lam (app (app (app ciszero (var 0)) (cnum 1))
    (app (app cmult (var 0)) (app (var 1) (app cpred (var 0)))))))

/-- ω = λx. x x  and  Ω = ω ω -/
def selfApp : Term := lam (app (var 0) (var 0))
def Omega : Term := app selfApp selfApp

/-! ## 3. Reading results back -/

def decodeBody : Term → Option Nat
  | var 0 => some 0
  | app (var 1) t => (decodeBody t).map (· + 1)
  | _ => none

/-- A normal form λf x. fⁿ x is read back as `n`. -/
def decodeNat : Term → Option Nat
  | lam (lam b) => decodeBody b
  | _ => none

def evalNat (t : Term) : Option Nat := (normalize 100000 t).bind decodeNat

def check (name : String) (ok : Bool) : IO Unit :=
  if ok then IO.println s!"  ok      {name}"
  else throw (IO.userError s!"FAILED  {name}")

-- Every line below is a test: if one fails, `lake build` fails.
#eval check "not true  = false" (normalize 100 (app cnot tru) == some fls)
#eval check "and true false = false" (normalize 100 (app (app cand tru) fls) == some fls)
#eval check "or false true  = true" (normalize 100 (app (app cor fls) tru) == some tru)
#eval check "succ 4    = 5" (evalNat (app csucc (cnum 4)) == some 5)
#eval check "2 + 3     = 5" (evalNat (app (app cplus (cnum 2)) (cnum 3)) == some 5)
#eval check "3 * 4     = 12" (evalNat (app (app cmult (cnum 3)) (cnum 4)) == some 12)
#eval check "2 ^ 3     = 8" (evalNat (app (app cpow (cnum 2)) (cnum 3)) == some 8)
#eval check "3 ^ 2     = 9" (evalNat (app (app cpow (cnum 3)) (cnum 2)) == some 9)
#eval check "pred 5    = 4" (evalNat (app cpred (cnum 5)) == some 4)
#eval check "pred 0    = 0" (evalNat (app cpred (cnum 0)) == some 0)
#eval check "iszero 0  = true" (normalize 100 (app ciszero (cnum 0)) == some tru)
#eval check "iszero 2  = false" (normalize 100 (app ciszero (cnum 2)) == some fls)
#eval check "fact 3    = 6   (Y combinator)" (evalNat (app cfact (cnum 3)) == some 6)
#eval check "Ω has no normal form within 1000 steps" (normalize 1000 Omega == none)

#eval IO.println s!"2 + 3 ⟶* {(normalize 100 (app (app cplus (cnum 2)) (cnum 3))).getD (var 0)}"
#eval IO.println s!"Ω ⟶ {(step Omega).getD (var 0)}"
#eval match run 100000 (app cfact (cnum 3)) with
  | some (t, n) => IO.println s!"fact 3 ⟶* {t}   ({n} β-steps)"
  | none => IO.println "fact 3: out of fuel"

/-! ## 4. Theorems about the deep embedding (checked by the kernel) -/

/-- I t ⟶ t, for **every** term t. -/
theorem step_I (t : Term) : step (app I t) = some t := rfl

/-- 2 + 3 reduces to 5. This is a kernel-checked computation, not a printed one. -/
theorem two_plus_three : normalize 20 (app (app cplus (cnum 2)) (cnum 3)) = some (cnum 5) := rfl

/-- Ω reduces to itself in one step ... -/
theorem step_Omega : step Omega = some Omega := rfl

/-- ... so no amount of fuel ever reaches a normal form: Ω diverges. -/
theorem Omega_diverges (n : Nat) : normalize n Omega = none := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [normalize, step_Omega, ih]

/-! ## 5. Simple types rule out self-application

A typing judgement `HasType Γ t A` for the simply-typed λ-calculus over the same `Term`s.
`Γ` lists the types of the variables, with de Bruijn index 0 first. -/

inductive Ty where
  | base : Ty
  | arrow : Ty → Ty → Ty
  deriving DecidableEq

def lookup : List Ty → Nat → Option Ty
  | [], _ => none
  | A :: _, 0 => some A
  | _ :: Γ, n + 1 => lookup Γ n

inductive HasType : List Ty → Term → Ty → Prop where
  | var {Γ i A} : lookup Γ i = some A → HasType Γ (.var i) A
  | lam {Γ t A B} : HasType (A :: Γ) t B → HasType Γ (.lam t) (.arrow A B)
  | app {Γ t u A B} : HasType Γ t (.arrow A B) → HasType Γ u A → HasType Γ (.app t u) B

/-- The identity is typable: ⊢ λx. x : base → base. -/
theorem I_typed : HasType [] I (.arrow .base .base) := .lam (.var rfl)

/-- No type is equal to a function type over itself (A = A → B is impossible). -/
theorem ne_arrow_self : ∀ (A B : Ty), A = .arrow A B → False
  | .base, _, h => by cases h
  | .arrow A₁ A₂, _, h => by
    injection h with h₁ _
    exact ne_arrow_self A₁ A₂ h₁

/-- `λx. x x` has **no** simple type, in any context. This is why the shallow embedding
(where every term is typed) cannot write ω, Ω or Y. -/
theorem selfApp_untypable (Γ : List Ty) (T : Ty) :
    ¬ HasType Γ (.lam (.app (.var 0) (.var 0))) T := by
  intro h
  cases h with
  | lam hbody =>
    cases hbody with
    | app hf hx =>
      cases hf with
      | var e₁ =>
        cases hx with
        | var e₂ =>
          rw [e₂] at e₁
          exact ne_arrow_self _ _ (Option.some.inj e₁)

#print axioms two_plus_three
#print axioms Omega_diverges
#print axioms selfApp_untypable

end HW14.Deep
