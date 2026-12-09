# HW14 — Lambda Calculus Redone in Lean 4 (用 Lean 重做 Lambda Calculus)

**Task (建議專案 1):** redo the lambda calculus in Lean.
Reference: [ccc115a/alg — week14-lean](https://github.com/ccc115a/alg/tree/main/_more/homework/week14-lean).

The reference writes Church encodings directly with Lean's `fun` and checks them with `#eval` and a few `rfl`
examples. This homework keeps that idea (Part 1) and adds two things the reference does not have:

1. **Proofs for every n**, not just examples. For example `toNat (cadd (church m) (church n)) = m + n` is proved for
   all `m n : Nat`, and the same for `*`, `^` and the predecessor.
2. **A deep embedding of the *untyped* λ-calculus** (Part 2). Terms are a Lean datatype and β-reduction is a Lean
   function, so Ω and the Y combinator, which are impossible in typed Lean, can be written and studied. Lean then
   proves that Ω diverges and that `λx. x x` has no simple type.

HW6 built an untyped λ-interpreter in Python. Part 2 is the same kind of machine, but here the kernel can *prove*
facts about it instead of only running it. All code was written for this homework. From the reference it reuses
only the overall idea and the `lakefile.toml` / `lean-toolchain` setup (Lean `v4.36.0`, core Lean, no Mathlib).

| File | What it contains |
|---|---|
| `LambdaCalculus/Shallow.lean` | Part 1: combinators I K S B C, Church booleans, numerals, pairs, `+ * ^ pred`, and ∀-correctness proofs |
| `LambdaCalculus/Deep.lean` | Part 2: de Bruijn `Term`, `lift`/`subst`, normal-order `step`, `normalize`, Church encodings as data, Y-combinator factorial, Ω, simple types |
| `LambdaCalculus.lean` | Root module (imports both parts) |
| `lakefile.toml`, `lean-toolchain` | Lake project, Lean 4.36.0 |
| `results.txt` | Output of a clean `lake build` (all `#eval` output, tests, `#print axioms`) |

## How to run

```bash
# once: install elan (the Lean version manager), see https://github.com/leanprover/elan
cd HW14
lake build        # type-checks every proof and runs every #eval test
```

`lake build` succeeds only if **every** theorem is accepted by the kernel *and* every `#eval check …` test in
`Deep.lean` passes, because a failing check throws an error. No `sorry` is used anywhere. `#print axioms` at the end
of each file lists the axioms each headline theorem depends on (see HW13 §6 for why that matters).

A clean build finishes with `Build completed successfully` and **no errors or warnings** (see `results.txt`).
The axiom report:

| Theorem | `#print axioms` | Why |
|---|---|---|
| `cadd_correct`, `cpred_correct`, `selfApp_untypable` | no axioms | pure induction, `rfl` and case analysis |
| `cexp_correct` | `Quot.sound` | uses `funext`, which Lean derives from `Quot.sound` |
| `two_plus_three`, `Omega_diverges` | `propext` | `two_plus_three` is just `rfl`, so the axiom must come from how Lean compiled the definitions it unfolds (`step`, `subst`, `normalize`), not from the proof itself. `propext` is one of Lean's three standard axioms |

None of them uses `sorryAx`, and none uses `Classical.choice`, so every proof is constructive.

---

## 0. Summary

| | Shallow embedding (Part 1) | Deep embedding (Part 2) |
|---|---|---|
| A λ-term is … | a Lean function `fun x => …` | a value of `inductive Term` |
| β-reduction is done by … | Lean itself (definitional unfolding) | our function `step` |
| Typed? | yes, Lean's types | no, any term can be applied to any term |
| Ω, Y, `x x` | **cannot be written** | can be written; Ω is proved to diverge |
| What is proved | Church `+ * ^ pred` correct **for all n**; boolean truth tables | `I t ⟶ t` for all t; `2 + 3 ⟶* 5`; Ω never normalises; `λx. x x` is untypable |

---

## 1. Shallow embedding: λ-terms are Lean functions (`Shallow.lean`)

A λ-term has three forms: a variable `x`, an abstraction `λx. b`, and an application `f a`. Lean has all three
(`x`, `fun x => b`, `f a`), and when Lean decides whether two terms are definitionally equal it performs
β-reduction. So a combinator's reduction rule is just `rfl`:

```lean
def S {α β γ : Type} : (α → β → γ) → (α → β) → α → γ := fun x y z => x z (y z)
theorem SKK_eq_I {α β : Type} (x : α) : S K (K : α → β → α) x = I x := rfl
```

**Booleans.** `ctrue = λt f. t` and `cfalse = λt f. f`. A Lean `example` would only check one case, so the theorems
check the whole truth table with `cases`:

```lean
theorem cand_correct (a b : Bool) : toBool (cand (ofBool a) (ofBool b)) = (a && b) := by
  cases a <;> cases b <;> rfl
```

**Numerals.** `n = λf x. fⁿ x`. `church : Nat → Ch α` builds the numeral of a Lean number, and
`toNat n = n Nat.succ 0` reads one back.

### 1.1 Proving Church arithmetic correct for every n

Running `#eval toNat (cadd (church 2) (church 3))` and seeing `5` only tests one input. To prove the statement for
all inputs, the file introduces the ordinary function `iter f n x = fⁿ x` and proves three lemmas by induction:

| Lemma | Statement | Meaning |
|---|---|---|
| `church_iter` | `church n f x = iter f n x` | a Church numeral *is* "apply f n times" |
| `iter_add` | `iter f (n + m) x = iter f m (iter f n x)` | f^(n+m) = f^m ∘ f^n |
| `iter_mul` | `iter (iter f n) m x = iter f (n * m) x` | (fⁿ)^m = f^(n·m) |

Each Church operation then reduces to one of these lemmas:

* `cadd m n = λf x. m f (n f x)` → f^m (f^n x) → `iter_add` → **`cadd_correct : … = m + n`**
* `cmul m n = λf. m (n f)` → (fⁿ)^m → `iter_mul` → **`cmul_correct : … = m * n`**
* `cexp m n = n m` → m composed n times. Induction on n with `iter_mul` gives f^(m^n) → **`cexp_correct : … = m ^ n`**
* `cpred` uses Kleene's pair trick: start from (0, 0) and apply (a, b) ↦ (b, b+1) n times.
  `pred_aux` proves by induction that after k steps the pair is (k − 1, k) → **`cpred_correct : … = n - 1`**
  (Lean's `-` on `Nat` stops at 0, which matches pred 0 = 0).

### 1.2 What the type system costs

In the untyped calculus `pow = λm n. n m` and `pred` just work. In Lean the numeral `n` has to be used at a
*different* type than `m`: `cexp (m : Ch α) (n : Ch (α → α))` and `cpred (n : Ch (CPair (Ch α)))`. Worse,
self-application `x x` cannot be written at all, because `x : α` would need `α = α → β`. Without `x x` there is no
Y combinator and no Ω. That is the reason for Part 2.

---

## 2. Deep embedding: the untyped λ-calculus as data (`Deep.lean`)

```lean
inductive Term where
  | var : Nat → Term          -- de Bruijn index
  | lam : Term → Term
  | app : Term → Term → Term
```

**de Bruijn indices.** `var k` refers to the λ that is k binders further out. So `λx. λy. x` is
`lam (lam (var 1))`. There are no variable names, so capture cannot happen, and α-equivalent terms are *equal*
values. (HW6 used names and had to rename variables to avoid capture.)

**Substitution** needs two helpers:
* `lift c t` adds 1 to every free variable of `t`. This is needed whenever a term is moved under one more λ.
* `subst j s t` replaces `var j` by `s` and moves the free variables above `j` down by one, because the λ that
  bound `j` is gone. Going under a λ means `j + 1` and `lift 0 s`.

**Reduction.** `step` does one step of normal-order (leftmost-outermost) reduction:
`(λ. b) u ⟶ subst 0 u b`. Otherwise it reduces the left side first, then the right side, then inside λ. It
returns `none` on a normal form. Normal order is used because it always finds a normal form when one exists
(the standardisation theorem), and Y-recursion needs that.

**Fuel.** Every Lean function must terminate, but untyped λ-terms do not have to. So
`normalize (fuel : Nat) t` stops after `fuel` steps and returns `none` if no normal form was reached.

### 2.1 Encodings and tests

`Deep.lean` defines `tru fls cnot cand cor`, `cnum n`, `csucc cplus cmult cpow cpred ciszero`, the Y combinator and

```
fact = Y (λr n. iszero n 1 (mult n (r (pred n))))
```

`decodeNat` reads a normal form `λf x. fⁿ x` back as `n`. Every test is an `#eval check …` that **throws** if it
fails, so a wrong answer stops `lake build`:

| Test | Expected |
|---|---|
| not true, and true false, or false true | false, false, true |
| succ 4, 2 + 3, 3 · 4 | 5, 5, 12 |
| 2³, 3² (`pow = λm n. n m`, untyped) | 8, 9 |
| pred 5, pred 0 | 4, 0 |
| iszero 0, iszero 2 | true, false |
| fact 3 using the Y combinator | 6 |
| Ω within 1000 steps | no normal form |

All 14 print `ok`. Normal order needs **646 β-steps** to reduce `fact 3` to `λ λ (1 (1 (1 (1 (1 (1 0))))))`, i.e. 6.

### 2.2 Theorems (checked by the kernel, not just run)

| Theorem | Statement | Proof idea |
|---|---|---|
| `step_I` | `∀ t, step (app I t) = some t` | `rfl`: β-reduction of `(λx. x) t` is definitional, *for every* `t` |
| `two_plus_three` | `normalize 20 (2 + 3) = some (cnum 5)` | `rfl`: the kernel performs the reduction itself |
| `step_Omega` | `step Ω = some Ω` | `rfl` |
| `Omega_diverges` | `∀ n, normalize n Ω = none` | induction on the fuel: each step gives Ω again |
| `ne_arrow_self` | `A = A → B` is impossible | structural recursion on `A` (a type cannot contain itself) |
| `selfApp_untypable` | `¬ HasType Γ (λx. x x) T` | inversion: `x` would need types `A'` and `A' → B` at once, which contradicts `ne_arrow_self` |

`HasType` is the typing judgement of the **simply-typed λ-calculus** on the same `Term`s
(var / lam / app rules, context `Γ` as a list). `selfApp_untypable` is the formal version of the observation in
§1.2: the typed world (and Lean itself, which is far richer but has the same restriction here) cannot contain ω,
Ω or Y. On the other hand, `Omega_diverges` shows that the untyped world contains terms that never terminate.

---

## 3. Shallow vs deep: what I learned

* **Shallow** is free: Lean does the reduction, and proofs about *meaning* (`cadd` really is `+`) are short.
  The cost is that only terms that Lean can type are allowed.
* **Deep** costs more (substitution and shifting have to be written by hand, and fuel is needed for termination),
  but in exchange it covers the whole untyped calculus, and *reduction itself* becomes something we can prove
  theorems about (`Omega_diverges`).
* Typed calculus = every term terminates but some programs cannot be written. Untyped calculus = everything can
  be written (Y gives general recursion) but some terms never terminate. Lean's `partial def` and the
  `fuel` argument here are two ways of dealing with that trade-off.
