import LambdaCalculus.Shallow
import LambdaCalculus.Deep

/-! # HW14: Lambda Calculus redone in Lean 4

* `LambdaCalculus/Shallow.lean`: λ-terms written directly as Lean `fun`s (Church encodings),
  with theorems that hold for *every* numeral, not just for examples.
* `LambdaCalculus/Deep.lean`: the untyped λ-calculus as a Lean datatype (de Bruijn indices).
  It has substitution, normal-order reduction and recursion with the Y combinator, plus proofs
  about Ω and about the simply-typed calculus. -/
