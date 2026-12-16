module

public import Elixir.Money.RoundingLawsTest
public import RoundingLemmas

@[expose] public section

/-!
Lemmas for the splitting laws S1 to S4 of the group "rounding" of
`Money.RoundingLawsTest`, about `Money.Rounding.split_decimal/5`.

With `N / D` the amount over the rounding unit, exactly, and `P = D * parts`,
`round_quotient/5` gives `N / P + a` units with `a` zero or one, and the
difference `difference/3` computes is `N - (N / P + a) * P`. When `a` is one
that is `N % P - P`, below zero, and `split_decimal/5` rounds again with
`:down`, so the share is always `N / P` units and the remainder `N % P`.
-/

open Lynx
open Elixir.Money.Rounding

namespace Elixir.Money.RoundingLawsTest

/-- The coefficient `round_quotient/5` gives: the quotient of the amount by
`parts` increments, moved away from zero as the mode says, times the increment. -/
def quotientCoef (mode : String) (s c e d i p : Int) : Int :=
  let N := (scaled c (e + d) i).1
  let D := (scaled c (e + d) i).2 * p
  (N / D + away mode s (N / D) (2 * (N % D)) D) * i

/-- `round_quotient/5` on a finite amount and valid arguments. -/
theorem round_quotient_eval (mode : String) (named : mode ∈ modes) (s c e d i p : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (bounded : e ≤ 6144) (digits : 0 ≤ d)
    (positive : 0 < i) (parts : 1 ≤ p) :
    «round_quotient/5» (decimalTerm s c e) (.integer p) (.integer d) (.integer i) (.atom mode) =
      .ok (.tuple #[.atom "ok", decimalTerm s (quotientCoef mode s c e d i p) (-d)]) := by
  obtain ⟨numerator, unit⟩ := scaled_bounds c (e + d) i nonneg positive
  have nonzero : (scaled c (e + d) i).2 * p ≠ 0 := by
    have := Int.mul_pos unit (show 0 < p by omega)
    omega
  have pair := scaled_fraction_eval c (e + d) i nonneg
  have small : ¬ 6144 < e := by omega
  have whole : ¬ p < 1 := by omega
  have divided := Erlang.erlang.«div/2_nonneg» _ _ numerator nonzero
  have remaindered := Erlang.erlang.«rem/2_nonneg» _ _ numerator nonzero
  have moved := increments_away_eval mode named
  have strict : Erlang.erlang.«=:=/2» (.atom "false") (.atom "true") = .ok (.atom "false") := by
    simp [Erlang.erlang.«=:=/2», Term.false]
  simp only [modes, List.mem_cons, List.not_mem_nil, or_false] at named
  rcases signed with rfl | rfl <;>
    rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp [«round_quotient/5», decimalTerm, Term.getMapKeys, quotientCoef, pair, moved, divided,
      remaindered, small, whole, nonneg, digits, positive, Erlang.erlang.«not/1»,
      Lynx.Except.orElse, strict] <;> done

/-- `Integer.pow/2` raises ten to a non-negative integer power. -/
theorem pow_ten (x : Int) (h : 0 ≤ x) :
    Elixir.Integer.«pow/2» (.integer 10) (.integer x) = .ok (.integer (10 ^ x.toNat)) := by
  have := integer_pow_any 10 x.toNat
  rwa [Int.toNat_of_nonneg h] at this

/-- `difference/3` of an amount and a share at exponent `-d`. -/
theorem difference_eval (s c e s' k d p : Int) :
    «difference/3» (decimalTerm s c e) (.integer p) (decimalTerm s' k (-d)) =
      .ok (.integer (c * 10 ^ (e - min e (-d)).toNat - p * k * 10 ^ (-d - min e (-d)).toNat)) := by
  have up := pow_ten (e - min e (-d)) (by omega)
  have down := pow_ten (-d - min e (-d)) (by omega)
  simp [«difference/3», decimalTerm, Term.getMapKeys, up, down]

/-- The decimal `remainder/3` builds from the difference `v` at exponent `l`. -/
def remainderTerm (s v l : Int) : Term :=
  if 0 < v then decimalTerm s v l
  else if v < 0 then decimalTerm (-s) (-v) l
  else decimalTerm 1 0 l

/-- `remainder/3` of an amount and a share at exponent `-d`. -/
theorem remainder_eval (s c e s' k d p : Int) :
    «remainder/3» (decimalTerm s c e) (.integer p) (decimalTerm s' k (-d)) =
      .ok (remainderTerm s
        (c * 10 ^ (e - min e (-d)).toNat - p * k * 10 ^ (-d - min e (-d)).toNat) (min e (-d))) := by
  have diff := difference_eval s c e s' k d p
  generalize c * 10 ^ (e - min e (-d)).toNat - p * k * 10 ^ (-d - min e (-d)).toNat = v at diff ⊢
  simp only [decimalTerm] at diff
  by_cases pos : 0 < v
  · simp [«remainder/3», decimalTerm, Term.getMapKeys, diff, remainderTerm, pos]
  · by_cases neg : v < 0
    · simp [«remainder/3», decimalTerm, Term.getMapKeys, diff, remainderTerm, pos, neg]
    · simp [«remainder/3», decimalTerm, Term.getMapKeys, diff, remainderTerm, pos, neg]

/-- The shortcut in `scaled_fraction/3` gives the quotient the exact fraction
gives, with the denominator times the parts. -/
theorem scaled_quotient (c sh i p : Int) (nonneg : 0 ≤ c) (positive : 0 < i) (parts : 1 ≤ p) :
    (scaled c sh i).1 / ((scaled c sh i).2 * p) = (exact c sh i).1 / ((exact c sh i).2 * p) := by
  by_cases up : 0 ≤ sh
  · simp [scaled, exact, up]
  · by_cases short : 2 < -sh ∧ c < 10 ^ (-sh - 2).toNat
    · obtain ⟨far, small⟩ := short
      obtain ⟨j, hj⟩ : ∃ j : Nat, (-sh).toNat = j + 2 := ⟨(-sh).toNat - 2, by omega⟩
      have lowered : (-sh - 2).toNat = j := by omega
      rw [lowered] at small
      have unit : (10 : Int) ^ (j + 2) = 10 ^ j * 100 := by
        rw [Int.pow_succ, Int.pow_succ, Int.mul_assoc]; rfl
      have power : (0 : Int) < 10 ^ j := Int.pow_pos (by omega)
      have whole : 1 ≤ i * p := by
        have := Int.mul_le_mul_of_nonneg_left parts (Int.le_of_lt positive)
        omega
      have spread : 10 ^ j * 100 ≤ 10 ^ j * 100 * (i * p) := by
        have := Int.mul_le_mul_of_nonneg_left whole (show (0 : Int) ≤ 10 ^ j * 100 by omega)
        simpa using this
      have shortened : 100 ≤ 100 * (i * p) := by omega
      have scaled_eq : scaled c sh i = (min c 1, 100 * i) := by
        simp [scaled, up, far, lowered, small]
      have exact_eq : exact c sh i = (c, i * (10 ^ j * 100)) := by
        simp [exact, up, hj, unit]
      rw [scaled_eq, exact_eq]
      simp only
      have regrouped : 100 * i * p = 100 * (i * p) := Int.mul_assoc _ _ _
      have spread_eq : i * (10 ^ j * 100) * p = 10 ^ j * 100 * (i * p) := by
        simp only [Int.mul_comm, Int.mul_assoc, Int.mul_left_comm]
      rw [regrouped, spread_eq, Int.ediv_eq_zero_of_lt (by omega) (by omega),
        Int.ediv_eq_zero_of_lt nonneg (by omega)]
    · simp [scaled, exact, up, short]

/-- The difference `difference/3` computes for a share of `k` units is the exact
numerator less `k` times the denominator times the parts. -/
theorem difference_exact (c e d i p k : Int) :
    c * 10 ^ (e - min e (-d)).toNat - p * (k * i) * 10 ^ (-d - min e (-d)).toNat =
      (exact c (e + d) i).1 - k * ((exact c (e + d) i).2 * p) := by
  by_cases up : 0 ≤ e + d
  · have lowest : min e (-d) = -d := by omega
    have shifted : (e - -d).toNat = (e + d).toNat := by omega
    have zero : (-d - -d).toNat = 0 := by omega
    rw [lowest, shifted, zero]
    simp [exact, up, Int.mul_comm, Int.mul_left_comm]
  · have lowest : min e (-d) = e := by omega
    have zero : (e - e).toNat = 0 := by omega
    have shifted : (-d - e).toNat = (-(e + d)).toNat := by omega
    rw [lowest, shifted, zero]
    simp [exact, up, Int.mul_comm, Int.mul_assoc, Int.mul_left_comm]

/-- `round_quotient/5` moves the quotient by zero or one increment. -/
theorem quotient_coef_away (mode : String) (s c e d i p : Int) (nonneg : 0 ≤ c)
    (positive : 0 < i) (parts : 1 ≤ p) :
    ∃ a, (a = 0 ∨ a = 1) ∧ quotientCoef mode s c e d i p =
      ((scaled c (e + d) i).1 / ((scaled c (e + d) i).2 * p) + a) * i := by
  obtain ⟨numerator, unit⟩ := scaled_bounds c (e + d) i nonneg positive
  have quotient : 0 ≤ (scaled c (e + d) i).1 / ((scaled c (e + d) i).2 * p) :=
    Int.ediv_nonneg numerator (Int.mul_nonneg (Int.le_of_lt unit) (by omega))
  refine ⟨_, ?_, rfl⟩
  have low := away_nonneg mode s _ (2 * ((scaled c (e + d) i).1 % ((scaled c (e + d) i).2 * p)))
    ((scaled c (e + d) i).2 * p) quotient
  have high := away_le_one mode s _ (2 * ((scaled c (e + d) i).1 % ((scaled c (e + d) i).2 * p)))
    ((scaled c (e + d) i).2 * p) quotient
  omega

/-- `round_quotient/5` with `:down` keeps the quotient. -/
theorem quotient_coef_down (s c e d i p : Int) :
    quotientCoef "down" s c e d i p =
      ((scaled c (e + d) i).1 / ((scaled c (e + d) i).2 * p)) * i := by
  simp [quotientCoef, away]

/-- `split_decimal/5` on a finite amount and valid arguments: whatever the mode,
the share is the exact quotient by `parts` units, truncated, and the remainder is
what is left over. -/
theorem split_decimal_eval (mode : String) (named : mode ∈ modes) (s c e d i p : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (above : -6176 ≤ e) (bounded : e ≤ 6144)
    (digits : 0 ≤ d) (positive : 0 < i) (parts : 1 ≤ p) :
    «split_decimal/5» (decimalTerm s c e) (.integer p) (.integer d) (.integer i) (.atom mode) =
      .ok (.tuple #[.atom "ok", .tuple #[
        decimalTerm s ((exact c (e + d) i).1 / ((exact c (e + d) i).2 * p) * i) (-d),
        remainderTerm s ((exact c (e + d) i).1 % ((exact c (e + d) i).2 * p)) (min e (-d))]]) := by
  obtain ⟨_, unit⟩ := exact_bounds c (e + d) i nonneg positive
  have whole : 0 < ((exact c (e + d) i).2 * p) := Int.mul_pos unit (by omega)
  have divided := Int.mul_ediv_add_emod (exact c (e + d) i).1 ((exact c (e + d) i).2 * p)
  have low := Int.emod_nonneg (exact c (e + d) i).1 (show ((exact c (e + d) i).2 * p) ≠ 0 by omega)
  have high := Int.emod_lt_of_pos (exact c (e + d) i).1 whole
  obtain ⟨a, moved, coef⟩ := quotient_coef_away mode s c e d i p nonneg positive parts
  rw [scaled_quotient c (e + d) i p nonneg positive parts] at coef
  have first :=
    round_quotient_eval mode named s c e d i p signed nonneg bounded digits positive parts
  have again := round_quotient_eval "down" (by simp [modes]) s c e d i p signed nonneg bounded
    digits positive parts
  rw [coef] at first
  rw [quotient_coef_down, scaled_quotient c (e + d) i p nonneg positive parts] at again
  have tried :=
    difference_eval s c e s (((exact c (e + d) i).1 / ((exact c (e + d) i).2 * p) + a) * i) d p
  rw [difference_exact] at tried
  have kept := difference_eval s c e s ((exact c (e + d) i).1 / ((exact c (e + d) i).2 * p) * i) d p
  rw [difference_exact] at kept
  have left := remainder_eval s c e s ((exact c (e + d) i).1 / ((exact c (e + d) i).2 * p) * i) d p
  rw [difference_exact] at left
  have notsmall : ¬ e < -6176 := by omega
  generalize (exact c (e + d) i).1 / ((exact c (e + d) i).2 * p) = q at *
  generalize (exact c (e + d) i).1 % ((exact c (e + d) i).2 * p) = r at *
  generalize ((exact c (e + d) i).2 * p) = n at *
  generalize (exact c (e + d) i).1 = x at *
  have truncated : x - q * n = r := by
    rw [Int.mul_comm]
    omega
  rw [truncated] at kept left
  rcases moved with rfl | rfl
  · rw [Int.add_zero] at first tried
    rw [truncated] at tried
    have kept_sign : ¬ r < 0 := by omega
    simp [«split_decimal/5», decimal_keys_coef, decimal_keys_exp, first, tried, left, notsmall,
      kept_sign]
  · have over : x - (q + 1) * n = r - n := by
      rw [Int.add_mul, Int.one_mul, Int.mul_comm q n]
      omega
    rw [over] at tried
    have negative : r - n < 0 := by omega
    simp [«split_decimal/5», «split_down/4», decimal_keys_coef, decimal_keys_exp, first, tried,
      again, left, notsmall, negative]

/-! The laws' specifications on the result `split_decimal_eval` gives. -/

theorem decimal_eval (s c e : Int) :
    «decimal/3» (.integer s) (.integer c) (.integer e) = .ok (decimalTerm s c e) := rfl

theorem value_at_eval (s c x l : Int) (h : l ≤ x) :
    «value_at/4» (.integer s) (.integer c) (.integer x) (.integer l) =
      .ok (.integer (s * c * 10 ^ (x - l).toNat)) := by
  have power := pow_ten (x - l) (by omega)
  simp [«value_at/4», power]

/-- The exact denominator is the increment times ten to the power of the unit's
exponent less the lower of the two exponents. -/
theorem exact_den (c e d i : Int) :
    (exact c (e + d) i).2 = i * 10 ^ (-d - min e (-d)).toNat := by
  by_cases up : 0 ≤ e + d
  · have zero : (-d - min e (-d)).toNat = 0 := by omega
    simp [exact, up, zero]
  · have shifted : (-d - min e (-d)).toNat = (-(e + d)).toNat := by omega
    simp [exact, up, shifted]

/-- S2: the share is a non-negative multiple of the increment at exponent `-d`
with the amount's sign, and the remainder a finite decimal. -/
theorem split_shaped (s q r l d i : Int) (hq : 0 ≤ q) (hr : 0 ≤ r) (positive : 0 < i) :
    «split_shaped?/4»
      (.tuple #[.atom "ok", .tuple #[decimalTerm s (q * i) (-d), remainderTerm s r l]])
      (.integer s) (.integer d) (.integer i) = .ok (.atom "true") := by
  have nonzero : i ≠ 0 := by omega
  have coef : 0 ≤ q * i := Int.mul_nonneg hq (Int.le_of_lt positive)
  have multiple : q * i % i = 0 := Int.mul_emod_left _ _
  have notneg : ¬ r < 0 := by omega
  by_cases pos : 0 < r <;>
    simp [«split_shaped?/4», «shaped?/4», remainderTerm, decimalTerm, Term.getMapKeys, pos, notneg,
      coef, multiple, nonzero, Erlang.erlang.«and/2»]

/-- S1: `parts` shares and the remainder add up to the amount. -/
theorem split_conserved (s c e d i p : Int) (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c)
    (positive : 0 < i) (parts : 1 ≤ p) :
    «conserved?/5»
      (.tuple #[.atom "ok", .tuple #[
        decimalTerm s (((exact c (e + d) i).1 / ((exact c (e + d) i).2 * p)) * i) (-d),
        remainderTerm s ((exact c (e + d) i).1 % ((exact c (e + d) i).2 * p)) (min e (-d))]])
      (.integer s) (.integer c) (.integer e) (.integer p) = .ok (.atom "true") := by
  obtain ⟨_, unit⟩ := exact_bounds c (e + d) i nonneg positive
  have whole : 0 < ((exact c (e + d) i).2 * p) := Int.mul_pos unit (by omega)
  have low := Int.emod_nonneg (exact c (e + d) i).1 (show ((exact c (e + d) i).2 * p) ≠ 0 by omega)
  have key := difference_exact c e d i p ((exact c (e + d) i).1 / ((exact c (e + d) i).2 * p))
  have divided := Int.mul_ediv_add_emod (exact c (e + d) i).1 ((exact c (e + d) i).2 * p)
  have lowest : min e (min (-d) (min e (-d))) = min e (-d) := by omega
  have amount := value_at_eval s c e (min e (-d)) (by omega)
  have share :=
    value_at_eval s (((exact c (e + d) i).1 / ((exact c (e + d) i).2 * p)) * i) (-d) (min e (-d))
      (by omega)
  have left :=
    value_at_eval s ((exact c (e + d) i).1 % ((exact c (e + d) i).2 * p)) (min e (-d)) (min e (-d))
      (by omega)
  have none := value_at_eval 1 0 (min e (-d)) (min e (-d)) (by omega)
  generalize (exact c (e + d) i).1 / ((exact c (e + d) i).2 * p) = q at *
  generalize (exact c (e + d) i).1 % ((exact c (e + d) i).2 * p) = r at *
  generalize ((exact c (e + d) i).2 * p) = n at *
  generalize (exact c (e + d) i).1 = x at *
  generalize min e (-d) = l at *
  rw [Int.mul_comm n q] at divided
  rw [Int.mul_assoc p] at key
  have notneg : ¬ r < 0 := by omega
  by_cases pos : 0 < r <;> rcases signed with rfl | rfl <;>
    simp [«conserved?/5», remainderTerm, decimalTerm, Term.getMapKeys, pos, notneg, lowest, amount,
      share, left, none] <;>
    (try simp only [Int.neg_mul, Int.mul_neg]) <;> omega

/-- S3: the remainder has the amount's sign, or is zero, and is less than `parts`
rounding units. -/
theorem split_bounded (s c e d i p : Int) (nonneg : 0 ≤ c) (positive : 0 < i) (parts : 1 ≤ p) :
    «bounded?/5»
      (.tuple #[.atom "ok", .tuple #[
        decimalTerm s (((exact c (e + d) i).1 / ((exact c (e + d) i).2 * p)) * i) (-d),
        remainderTerm s ((exact c (e + d) i).1 % ((exact c (e + d) i).2 * p)) (min e (-d))]])
      (.integer s) (.integer p) (.integer d) (.integer i) = .ok (.atom "true") := by
  obtain ⟨_, unit⟩ := exact_bounds c (e + d) i nonneg positive
  have whole : 0 < ((exact c (e + d) i).2 * p) := Int.mul_pos unit (by omega)
  have low := Int.emod_nonneg (exact c (e + d) i).1 (show ((exact c (e + d) i).2 * p) ≠ 0 by omega)
  have high := Int.emod_lt_of_pos (exact c (e + d) i).1 whole
  have den := exact_den c e d i
  have lowest : min (min e (-d)) (-d) = min e (-d) := by omega
  have left :=
    value_at_eval 1 ((exact c (e + d) i).1 % ((exact c (e + d) i).2 * p)) (min e (-d)) (min e (-d))
      (by omega)
  have none := value_at_eval 1 0 (min e (-d)) (min e (-d)) (by omega)
  have increment := value_at_eval 1 i (-d) (min e (-d)) (by omega)
  generalize (exact c (e + d) i).1 % ((exact c (e + d) i).2 * p) = r at *
  rw [den] at high
  generalize min e (-d) = l at *
  have swapped := Int.mul_comm (i * 10 ^ (-d - l).toNat) p
  have notneg : ¬ r < 0 := by omega
  by_cases pos : 0 < r <;>
    simp [«bounded?/5», remainderTerm, decimalTerm, Term.getMapKeys, pos, notneg, lowest, left,
      none, increment] <;> omega

/-- The truncated share and the remainder are non-negative. -/
theorem split_nonneg (c e d i p : Int) (nonneg : 0 ≤ c) (positive : 0 < i) (parts : 1 ≤ p) :
    0 ≤ (exact c (e + d) i).1 / ((exact c (e + d) i).2 * p) ∧
      0 ≤ (exact c (e + d) i).1 % ((exact c (e + d) i).2 * p) := by
  obtain ⟨numerator, unit⟩ := exact_bounds c (e + d) i nonneg positive
  have whole : 0 < ((exact c (e + d) i).2 * p) := Int.mul_pos unit (by omega)
  exact ⟨Int.ediv_nonneg numerator (Int.le_of_lt whole), Int.emod_nonneg _ (by omega)⟩

end Elixir.Money.RoundingLawsTest
