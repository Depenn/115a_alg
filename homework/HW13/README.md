# HW13 — What Lean Proves, and Why That Counts as a Proof (Lean 證明了什麼？為何那樣就算證明完畢)

**Task (請寫一份 README 說明你看懂了 Lean 證明什麼？為何那樣就算證明完畢):** explain what the Lean proofs in
[lean-minilib](https://github.com/ccc-lean/lean-minilib/) prove, and why Lean accepting them means the proof is finished.

The source I read is lean-minilib at commit `a5250e1` (2026-12-02), with toolchain `leanprover/lean4:v4.36.0`.
The [minilib book](https://ccc-lean.github.io/lean-minilib-books/book/html/Logic.html) covers an older version, so all
code below is copied from the repo itself, not from the book. Some long proofs are shortened with `...`.
I read the source and did not compile it myself; that the proofs compile comes from the repo's CI (`lake build` and
the axiom audit in §6.5).

| § | Topic | minilib file |
|---|---|---|
| 1 | How Lean works: a proposition is a type, a proof is a program | — |
| 2 | Classical logic from one axiom: `em` → `by_contra` → `dne` → De Morgan | `Minilib/Logic.lean` |
| 3 | Cantor's theorem (diagonal argument) | `Minilib/Function.lean` |
| 4 | Every n ≥ 2 has a prime factor; there are infinitely many primes | `Minilib/NumberTheory.lean` |
| 5 | x² = p·y² has no solution (√p is irrational), by infinite descent | `Minilib/NumberTheory.lean` |
| 6 | **Why "accepted by Lean" = "proof finished"** | — |
| 7 | What Lean does *not* guarantee | — |

---

## 0. Summary

* **What Lean proves:** a Lean file states theorems as *types* and gives each one a proof *term*. minilib starts from
  very few assumptions (`em`, the excluded middle, plus the axioms for the real numbers) and builds about 9,000 lines of
  logic, set theory, number theory, algebra and calculus on top of them. The proofs include Cantor's theorem, infinitely
  many primes, √p irrational, Fermat's little theorem, IVT/MVT, and many others.
* **Why it is finished:** a proof is done when
  1. the goal list is empty (`no goals`),
  2. the small **kernel** type-checks the final term against the stated proposition,
  3. no `sorry` is used,
  4. every recursion/induction is well-founded (so no circular reasoning),
  5. `#print axioms` lists only the axioms we agreed to accept.

  minilib's CI checks condition 5 for *every* constant with `scripts/AxiomAudit.lean`. Anything outside the whitelist,
  including `sorryAx`, fails the build.
* **The limit:** Lean checks that the proof matches the *formal statement*. It cannot check that the formal statement
  means what we think it means, so a human still has to read the definitions (for example the definition of `Prime`).

---

## 1. How Lean works: propositions are types, proofs are programs

Lean is a programming language and a proof checker at the same time. The bridge between the two is the
**Curry–Howard correspondence (命題即型別，證明即程式):**

| Logic | Lean |
|---|---|
| proposition `P` | a type `P : Prop` |
| a proof of `P` | a value (term) `h : P` |
| `P → Q` (implication) | a function that turns a proof of `P` into a proof of `Q` |
| `P ∧ Q` | a pair `⟨hp, hq⟩` |
| `P ∨ Q` | either `Or.inl hp` or `Or.inr hq` |
| `¬ P` | `P → False`, a function that turns a proof of `P` into a contradiction |
| `∀ x, P x` | a function that takes any `x` and returns a proof of `P x` |
| `∃ x, P x` | a pair `⟨witness, proof that P holds for it⟩` |
| `False` | a type with no values, so it cannot be proved |

So `theorem name : P := proof` means *"here is a value of type `P`"*. Checking the proof is the same thing as
checking the type of a program, just like a compiler checks that `int f() { return "hi"; }` is wrong.

Simple example from `Logic.lean`:

```lean
theorem imp_trans {p q r : Prop} (h1 : p → q) (h2 : q → r) : p → r :=
  fun hp => h2 (h1 hp)
```

*"If p → q and q → r, then p → r."* The proof is function composition: given a proof `hp` of `p`, `h1 hp` is a proof
of `q`, and `h2 (h1 hp)` is a proof of `r`. The type checker confirms that the result has type `r`, so the theorem holds.

Most proofs are written with **tactics** (`by intro …; cases …; exact …`). Tactics are *commands that build the proof
term step by step*. While you write them, Lean shows the current **goal** (what you still need to prove) and the
**hypotheses** (what you already have) in the Infoview panel. The tactics are only a convenience; in the end they
produce a term, and that term is what gets checked.

---

## 2. Classical logic from one axiom (`Minilib/Logic.lean`)

Lean's built-in logic is **intuitionistic (直覺主義)**: to prove `p ∨ q` you must say *which one* holds. minilib adds
exactly one axiom to make it classical:

```lean
/-- 排中律：每個命題非真即假。 -/
axiom em (p : Prop) : p ∨ ¬ p
```

`axiom` is the only way to get a value *without* constructing it. Everything else in the file is a theorem derived from
it.

**Proof by contradiction (反證法).** "If assuming ¬p leads to False, then p":

```lean
theorem by_contra {p : Prop} (h : ¬ p → False) : p := by
  cases em p with
  | inl hp => exact hp            -- case p is true: done
  | inr hnp => exact absurd hnp h -- case ¬p: h hnp gives False, and from False anything follows
```

`cases em p` splits into the two cases that `em` provides. Each case must close its goal `p`. In the second case we
have `hnp : ¬p` and `h : ¬p → False`, so `h hnp : False`, and `absurd` turns a contradiction into any goal.

**Double negation (雙重否定)** then follows from `by_contra`:

```lean
theorem dne {p : Prop} (h : ¬ ¬ p) : p := by
  refine by_contra fun hn => h ?_
  exact fun hp => hn hp
```

**Where the axiom is really needed.** The two De Morgan laws look symmetric, but they are not:

```lean
/-- 德摩根律（析取版），直覺主義可證。 -/
theorem demorgan_or {p q : Prop} : ¬ (p ∨ q) ↔ ¬ p ∧ ¬ q :=
  ⟨fun h => ⟨fun hp => h (Or.inl hp), fun hq => h (Or.inr hq)⟩,
   fun h hpq => by
    cases hpq with
    | inl hp => exact h.left hp
    | inr hq => exact h.right hq⟩

/-- 德摩根律（合取版），需排中律。 -/
theorem demorgan_and {p q : Prop} : ¬ (p ∧ q) ↔ ¬ p ∨ ¬ q := ⟨fun h => by
    cases em (¬ p) with ...
```

* `demorgan_or` is built from plain functions and pairs. It uses no axiom.
* `demorgan_and` has to *produce* `¬p ∨ ¬q`, which means picking a side. From `¬(p ∧ q)` alone we cannot tell which
  side is true, so the proof calls `em (¬ p)` to split the cases.

Lean can make this difference visible: `#print axioms` lists the axioms a theorem depends on, so `demorgan_and`
should show `Minilib.em` and `demorgan_or` should not (see §6.5). Lean records *exactly* which assumptions each theorem uses.
The same is true for `not_forall` (`¬∀x, p x ↔ ∃x, ¬p x`), which also needs `em`.

**Peano's axioms are not axioms here.** `Nat` is an inductive type built into Lean (`zero` and `succ`). Induction is
just its recursor:

```lean
theorem peano_induction {P : Nat → Prop} (h0 : P 0) (hs : ∀ n, P n → P (n + 1)) :
    ∀ n, P n := Nat.rec h0 hs
```

The kernel already knows that `Nat.rec` is valid for an inductive type, so no new axiom is needed.

---

## 3. Cantor's theorem (`Minilib/Function.lean`)

**Statement:** no function `f : α → Set α` is surjective (onto). In other words, a set always has strictly more subsets
than elements. In minilib a set is just a predicate, `Set α := α → Prop`.

```lean
theorem cantor (f : α → Set α) : ¬ Function.Surjective f := by
  intro hsurj
  obtain ⟨a, ha⟩ := hsurj (fun x => ¬ x ∈ f x)
  have h : a ∈ f a ↔ ¬ a ∈ f a := by
    constructor
    · intro hmem; have := hmem; rw [ha] at this; exact this
    · intro hn; rw [ha]; exact hn
  cases em (a ∈ f a) with
  | inl hin => exact (h.mp hin) hin
  | inr hout => exact hout (h.mpr hout)
```

What each step does:

| Step | Goal / new fact | Meaning |
|---|---|---|
| `intro hsurj` | goal becomes `False` | proving `¬ Surjective f` means: assume `f` is surjective, reach a contradiction |
| `hsurj (fun x => ¬ x ∈ f x)` | `a`, `ha : f a = D` | the **diagonal set** D = { x ∣ x ∉ f x } must be hit by some `a` |
| `have h` | `a ∈ f a ↔ ¬ a ∈ f a` | rewrite `f a` as D: "a is in f a" means exactly "a is not in f a" |
| `cases em (a ∈ f a)` | both cases reach `False` | if a ∈ f a, then a ∉ f a; if a ∉ f a, then a ∈ f a |

The proof is the same diagonal argument used for the halting problem in HW12. Lean checks every step: `rw [ha]` only
works because `ha` really says `f a = D`, and each `exact` must have exactly type `False`.

---

## 4. Prime factors and infinitely many primes (`Minilib/NumberTheory.lean`)

First minilib *defines* what a prime is. This definition is the part a human must read and agree with (see §7):

```lean
def Prime (p : Nat) : Prop := 2 ≤ p ∧ ∀ m, m ∣ p → m = 1 ∨ m = p
```

### 4.1 Every n ≥ 2 has a prime factor (strong induction)

```lean
theorem exists_prime_dvd (n : Nat) : 2 ≤ n → ∃ p, Prime p ∧ p ∣ n := by
  induction n using Nat.strongRecOn with
  | _ n ih =>
    intro hn
    cases em (Prime n) with
    | inl hp => exact ⟨n, hp, Nat.dvd_refl n⟩          -- n is prime: take p = n
    | inr hnp =>
      have hm : ∃ m, m ∣ n ∧ m ≠ 1 ∧ m ≠ n := ...       -- n not prime: it has a proper divisor m
      obtain ⟨m, hmn, hm1, hmne⟩ := hm
      ...
      obtain ⟨p, hp, hpm⟩ := ih m (by omega) (by omega) -- m < n, so the induction hypothesis applies
      exact ⟨p, hp, Nat.dvd_trans hpm hmn⟩               -- p ∣ m and m ∣ n, so p ∣ n
```

* `Nat.strongRecOn` gives the **strong induction hypothesis** `ih : ∀ m < n, 2 ≤ m → ∃ p, Prime p ∧ p ∣ m`.
* To use `ih m`, Lean requires a proof that `m < n` (and `2 ≤ m`). Here `by omega` proves these from
  `m ∣ n`, `m ≠ 1`, `m ≠ n` and `m ≤ n`. Without that proof the call does not type-check. This is how Lean blocks
  circular reasoning: you can only use the hypothesis for *smaller* numbers.
* The goal is an `∃`, so the proof must give an actual prime `p` together with evidence that `p` is prime and divides `n`.

### 4.2 Infinitely many primes (Euclid)

"There are infinitely many primes" is stated as **"for every n there is a prime bigger than n"**:

```lean
theorem exists_prime_gt (n : Nat) : ∃ p, n < p ∧ Prime p := by
  have h2 : 2 ≤ fact n + 1 := by have := fact_pos n; omega
  obtain ⟨p, hp, hpd⟩ := exists_prime_dvd (fact n + 1) h2   -- p is a prime factor of n! + 1
  refine ⟨p, Nat.lt_of_not_le fun hpn => ?_, hp⟩           -- claim n < p; assume p ≤ n and get False
  have hdf : p ∣ fact n := dvd_fact (by have := hp.left; omega) hpn -- p ≤ n, so p ∣ n!
  have h1 : p ∣ 1 := (Nat.dvd_add_right hdf).mp hpd         -- p ∣ n! and p ∣ n!+1, so p ∣ 1
  have := hp.left                                           -- 2 ≤ p
  rw [Nat.dvd_one.mp h1] at this                            -- but p ∣ 1 means p = 1, so 2 ≤ 1
  omega                                                     -- contradiction
```

This is exactly the proof from school: take a prime factor `p` of `n! + 1`. If `p ≤ n` then `p` divides `n!`, so it
divides the difference `1`, which is impossible. Lean makes every "so" explicit and checks it: `dvd_fact` is a lemma
proved earlier in the file, and `Nat.dvd_add_right` / `Nat.dvd_one` are lemmas from Lean core.

---

## 5. x² = p·y² has no solution: √p is irrational (infinite descent)

```lean
theorem no_sqrt_prime {p : Nat} (hp : Prime p) (x : Nat) :
    ∀ y : Nat, y ≠ 0 → x * x ≠ p * y * y := by
  induction x using Nat.strongRecOn with
  | _ x ih =>
    intro y hy h                                     -- assume x² = p·y² with y ≠ 0
    have hdvd : p ∣ x * x := ⟨y * y, by rw [h, Nat.mul_assoc]⟩
    have hpx : p ∣ x := (euclid_lemma hp hdvd).elim id id   -- Euclid's lemma: p ∣ x·x ⇒ p ∣ x
    obtain ⟨k, hk⟩ := hpx                            -- x = p·k
    have hyk : y * y = p * k * k := ...              -- p²k² = p·y², so y² = p·k²
    have hyx : y < x := ...                          -- the new solution (y, k) is smaller
    have hk0 : k ≠ 0 := ...
    exact ih y hyx k hk0 hyk                         -- the smaller solution cannot exist either
```

The idea of **infinite descent (無窮遞降)**: if (x, y) is a solution, then (y, k) is a *smaller* solution, then a
smaller one again, forever. Natural numbers cannot decrease forever, so no solution exists.

In Lean this "forever" is replaced by strong induction on `x`. The last line `ih y hyx k hk0 hyk` uses the induction
hypothesis for `y`, and it is only allowed because `hyx : y < x` was proved before. If that step were missing, the
proof would be circular, and Lean would refuse it. The repo uses this theorem with p = 2
(`no_sqrt_two`) and later in `Minilib/Sqrt.lean` to prove `Real.sqrt_prime_irrational`.

---

## 6. Why "accepted by Lean" means "proof finished" (為何那樣就算證明完畢)

On paper, a proof is finished when a reader believes there are no gaps. In Lean, a proof is finished when **a machine
has checked that there are no gaps**. These are the conditions:

### 6.1 The goal list is empty

Each tactic changes the list of goals. `cases em p` turns one goal into two; `exact h` closes a goal only if `h` has
*exactly* the goal's type. When the last goal is closed, the Infoview shows **`no goals`**. If anything is left, Lean
reports `unsolved goals` and shows what is missing. You cannot "hand-wave" a case; every branch of every `cases` must
be closed.

### 6.2 The kernel checks the final term

The tactics, including automatic ones like `omega` (linear arithmetic), `simp` (rewriting) and `decide`, do not have the
final word. They only *build a proof term*. That term is then sent to Lean's **kernel (核心)**, a small program
that knows only the rules of the type theory (function application, inductive types, definitional unfolding).
The kernel type-checks the term again from scratch.

This is the **de Bruijn criterion**: you do not have to trust the large and complicated parts (the tactic framework,
`omega`, the elaborator), only the small kernel. If `omega` had a bug and produced a wrong term, the kernel would reject
it.

### 6.3 No `sorry`

`sorry` is a placeholder that "proves" anything, so that you can work on an unfinished file. Lean compiles a file with
`sorry` but prints `declaration uses 'sorry'`, and the theorem then depends on the axiom `sorryAx`. A proof with
`sorry` is **not** finished. minilib's CI rejects it (see 6.5).

### 6.4 Recursion and induction must be well-founded

A theorem cannot use itself on the same input; that would be circular reasoning ("p is true because p is true").
Lean only accepts recursion that is structural (on `n + 1` you may use `n`) or well-founded with a proof that the
argument decreases. In §4.1 and §5 this is the `m < n` and `y < x` that must be proved before `ih` can be used.

### 6.5 `#print axioms` shows exactly what the theorem rests on

Every proof finally depends on some axioms, the statements accepted without proof. Lean can list them with
`#print axioms`. Reading the proofs in §2, I expect:

```lean
#print axioms Minilib.demorgan_or     -- expected: no axioms (built only from functions and pairs)
#print axioms Minilib.demorgan_and    -- expected: includes Minilib.em (it calls em)
```

(I did not install Lean on this machine, so these are predictions from reading the code, not captured output.)

minilib turns this into a rule. `scripts/AxiomAudit.lean` walks over **every** constant in the `Minilib` namespace and
fails the CI if any of them uses an axiom outside this whitelist:

```lean
def allowedAxioms : List Name :=
  [``propext, ``Quot.sound, ``Classical.choice,                     -- Lean's 3 standard axioms
   `Minilib.em, `Minilib.Real, `Minilib.instLinearOrderedFieldReal, -- minilib's 4 axioms
   `Minilib.completeness]
```

`sorryAx` is not on the list, so a `sorry` anywhere breaks the build. The README calls this **公理透明 (axiom
transparency)**: the whole library rests on these 4 axioms, plus the fields of the algebra classes (`Group`, `Ring`,
`ProbSpace`, …), which are assumptions about *any* structure you apply the theorem to.

### 6.6 Putting it together

`lake build` succeeds **and** the axiom audit passes ⇒ every theorem in minilib:

* has a proof term with exactly the stated type (6.1, 6.2),
* has no gaps (6.3) and no circular steps (6.4),
* follows from the listed axioms and nothing else (6.5).

That is the meaning of "證明完畢" in Lean. It is stronger than a paper proof, because the checking is mechanical and
complete: a missing case, a wrong rewrite, or a step that only "looks obvious" is rejected.

---

## 7. What Lean does *not* guarantee

Lean checks *proof ⟶ statement*. It does not check *statement ⟶ what we meant*. Three things are left to a human:

1. **The definitions must mean what we think.** `exists_prime_gt` proves something about `Prime` as defined in
   §4 (`2 ≤ p` and only divisors 1 and p). That definition is correct. But if someone wrote `def Prime (p) := True`,
   the theorem would still compile and would mean nothing. Likewise "infinitely many primes" is stated as
   `∀ n, ∃ p, n < p ∧ Prime p`, and you have to agree that this phrasing really means "infinitely many".
2. **The axioms must be acceptable.** The real-number axioms (`Real`, ordered field, completeness) are assumed, not
   built from the rationals. If they were inconsistent, everything could be proved. They are the standard axioms of
   the real numbers, so this is the same trust a math textbook asks for, but now it is written down and auditable.
3. **The kernel and the hardware must be correct.** This is a very small trusted base, but it is not zero.

So, "Lean accepted it" means: *from these axioms, this exact formal statement follows, with no gaps.* Reading the
statement and the definitions is still the human's job, and that is why this README quotes them.

---

## References

1. lean-minilib — https://github.com/ccc-lean/lean-minilib/ (commit `a5250e1`)
2. minilib book (older version) — https://ccc-lean.github.io/lean-minilib-books/book/html/Logic.html
3. Lean install manual — https://lean-lang.org/install/manual/
4. [用Lean學AI數學證明](https://cccbook.github.io/cccbook2026/%E9%9B%BB%E8%85%A6/%E6%95%B8%E5%AD%B8/%E7%94%A8Lean%E5%AD%B8AI%E6%95%B8%E5%AD%B8%E8%AD%89%E6%98%8E/)
5. [用Lean學數學](https://cccbook.github.io/cccbook2026/%E9%9B%BB%E8%85%A6/%E6%95%B8%E5%AD%B8/%E7%94%A8Lean%E5%AD%B8%E6%95%B8%E5%AD%B8/)
