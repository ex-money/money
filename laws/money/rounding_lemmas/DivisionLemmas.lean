module

public import Elixir.Money.RoundingLawsTest
public import IntegerLemmas

@[expose] public section

/-!
Lemmas for the law A3 of the group "rounding" of `Money.RoundingLawsTest`,
about `Money.Arithmetic.div/2`.

`digit_count_eval` shows `digit_count/1`, the length of `Integer.digits/1`,
counts the decimal digits of a non-negative integer. `align_eval` puts the
dividend between one and ten divisors, so the truncated quotient has exactly
35 digits: `digits_round_eval` shows `exact_digits/3` and
`round_to_precision/3` either drop one digit, rounding half to even with
`round_half_even/4`, or strip the zeros of an exact quotient and keep it.
`quotient_eval` compares the result with the exact quotient at a common
exponent, and `scale_down` carries the bound to the exponent the law uses.
-/

open Lynx

namespace Elixir.Money.RoundingLawsTest

/-- The number of decimal digits of a natural number, 0 for 0. -/
def numDigits (n : Nat) : Nat := if n = 0 then 0 else numDigits (n / 10) + 1
decreasing_by omega

/-- `Integer.digits/3` puts the digits of a natural number before its
accumulator. -/
theorem digits_eval (n : Nat) : ∀ acc : List Term,
    ∃ digits : List Term, Elixir.Integer.«digits/3» (.integer n) (.integer 10) (.list acc) =
      .ok (.list (digits ++ acc)) ∧ digits.length = numDigits n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro acc
    by_cases zero : n = 0
    · subst zero
      refine ⟨[], ?_, by simp [numDigits]⟩
      rw [Elixir.Integer.«digits/3».eq_def]
      simp
    · obtain ⟨digits, step, length⟩ := ih (n / 10) (by omega) (.integer (n % 10 : Nat) :: acc)
      refine ⟨digits ++ [.integer (n % 10 : Nat)], ?_, ?_⟩
      · rw [Elixir.Integer.«digits/3».eq_def]
        split
        · rename_i heq; simp at heq; omega
        · have divided := Erlang.erlang.«div/2_nonneg» (n : Int) 10 (by omega) (by omega)
          have remainder := Erlang.erlang.«rem/2_nonneg» (n : Int) 10 (by omega) (by omega)
          simp only [divided, remainder, bind, Except.bind]
          have cast : ((n : Int) / 10) = ((n / 10 : Nat) : Int) := by omega
          have cast_rem : ((n : Int) % 10) = ((n % 10 : Nat) : Int) := by omega
          rw [cast, cast_rem]
          simpa using step
      · rw [numDigits]; simp [zero, length]

/-- The number of digits `digit_count/1` gives: 1 for 0. -/
def digitsOf (n : Int) : Nat := if n = 0 then 1 else numDigits n.toNat

/-- `digit_count/1` counts the decimal digits of a non-negative integer. -/
theorem digit_count_eval (n : Int) (nonneg : 0 ≤ n) :
    Elixir.Money.Arithmetic.«digit_count/1» (.integer n) = .ok (.integer (digitsOf n)) := by
  by_cases zero : n = 0
  · subst zero
    simp [Elixir.Money.Arithmetic.«digit_count/1», Elixir.Integer.«digits/1»,
      Elixir.Integer.«digits/2», digitsOf]
    exact Erlang.erlang.«length/1_list» [.integer 0]
  · obtain ⟨digits, step, length⟩ := digits_eval n.toNat []
    have cast : ((n.toNat : Nat) : Int) = n := Int.toNat_of_nonneg nonneg
    rw [cast] at step
    simp at step
    simp [Elixir.Money.Arithmetic.«digit_count/1», Elixir.Integer.«digits/1»,
      Elixir.Integer.«digits/2», step, length, digitsOf, zero]
    done

/-- A positive natural number lies between the powers of ten its digits give. -/
theorem numDigits_bounds (n : Nat) (positive : 0 < n) :
    10 ^ (numDigits n - 1) ≤ n ∧ n < 10 ^ numDigits n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    rw [numDigits]
    simp only [Nat.ne_of_gt positive, ite_false]
    by_cases small : n < 10
    · have tenth : n / 10 = 0 := Nat.div_eq_of_lt small
      rw [tenth, numDigits]
      simp
      omega
    · obtain ⟨low, high⟩ := ih (n / 10) (by omega) (by omega)
      have digits : 1 ≤ numDigits (n / 10) := by
        rcases Nat.eq_zero_or_pos (numDigits (n / 10)) with h | h
        · rw [h] at high; simp at high; omega
        · exact h
      constructor
      · rw [show numDigits (n / 10) + 1 - 1 = (numDigits (n / 10) - 1) + 1 by omega, Nat.pow_succ]
        exact (Nat.le_div_iff_mul_le (by omega)).mp low
      · rw [Nat.pow_succ]
        exact (Nat.div_lt_iff_lt_mul (by omega)).mp high

/-- Whether a quotient lies beyond its digits: `remainder != 0`. -/
def beyondOf (r : Int) : Term := if r = 0 then .atom "false" else .atom "true"

/-- `half_even_increment/4` for one dropped digit `m`, with the quotient's
remainder `r` over the divisor `d`, rounds `10 × kept + m + r / d` to the
nearest multiple of ten: twice the error is at most ten divisors. -/
theorem increment_eval (m k r d : Int) (low : 0 ≤ m) (high : m < 10) (kept : 0 ≤ k)
    (positive : 0 < d)
    (rn : 0 ≤ r) (rd : r < d) :
    ∃ i : Int, Elixir.Money.Arithmetic.«half_even_increment/4» (.integer (2 * m)) (.integer 10)
        (beyondOf r) (.integer k) = .ok (.integer i) ∧ (i = 0 ∨ i = 1) ∧
      -(10 * d) ≤ 2 * ((10 * i - m) * d - r) ∧ 2 * ((10 * i - m) * d - r) ≤ 10 * d := by
  have cases : m = 0 ∨ m = 1 ∨ m = 2 ∨ m = 3 ∨ m = 4 ∨ m = 5 ∨ m = 6 ∨ m = 7 ∨ m = 8 ∨
      m = 9 := by omega
  rcases cases with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
  all_goals first
    | (refine ⟨0, ?_, by simp, by omega, by omega⟩
       simp [Elixir.Money.Arithmetic.«half_even_increment/4»]; done)
    | (refine ⟨1, ?_, by simp, by omega, by omega⟩
       simp [Elixir.Money.Arithmetic.«half_even_increment/4»]; done)
    | skip
  by_cases zero : r = 0
  · subst zero
    have parity : k.tmod 2 = 0 ∨ k.tmod 2 = 1 := by
      rw [Int.tmod_eq_emod_of_nonneg kept]; exact Int.emod_two_eq k
    refine ⟨k.tmod 2, ?_, parity, ?_, ?_⟩
    · simp [Elixir.Money.Arithmetic.«half_even_increment/4», beyondOf]
    all_goals rcases parity with h | h <;> rw [h] <;> omega
  · refine ⟨1, ?_, by simp, by omega, by omega⟩
    simp [Elixir.Money.Arithmetic.«half_even_increment/4», beyondOf, zero]

/-- The error of rounding `10 × k + m` with remainder `r` over `d` up by `i`
tens. -/
theorem round_error (k m i d r : Int) :
    (k + i) * 10 * d - ((m + 10 * k) * d + r) = (10 * i - m) * d - r := by
  grind

/-- `round_half_even/4` dropping one digit of a coefficient below `10^35`
rounds it, with its remainder `r` over `d`, to at most 34 digits within half
a unit of the last kept digit: `w` is the number of digits dropped, 2 after a
carry to `10^34`. -/
theorem round_one_eval (c e r d : Int) (nonneg : 0 ≤ c) (below : c < 10 ^ 35)
    (positive : 0 < d) (rn : 0 ≤ r) (rd : r < d) :
    ∃ q w : Int, Elixir.Money.Arithmetic.«round_half_even/4» (.integer c) (.integer e)
        (.integer 1) (beyondOf r) = .ok (.tuple #[.integer q, .integer (e + w)]) ∧
      (w = 1 ∨ w = 2) ∧ 0 ≤ q ∧ q < 10 ^ 34 ∧
      -(10 ^ w.toNat * d) ≤ 2 * (q * 10 ^ w.toNat * d - (c * d + r)) ∧
      2 * (q * 10 ^ w.toNat * d - (c * d + r)) ≤ 10 ^ w.toNat * d := by
  have unit := pow_ten 1 (by omega)
  have top := pow_ten 34 (by omega)
  have divided := Erlang.erlang.«div/2_nonneg» c 10 nonneg (by omega)
  have remainder := Erlang.erlang.«rem/2_nonneg» c 10 nonneg (by omega)
  have parts := Int.emod_add_mul_ediv c 10
  have mlow : 0 ≤ c % 10 := Int.emod_nonneg c (by omega)
  have mhigh : c % 10 < 10 := Int.emod_lt_of_pos c (by omega)
  have klow : 0 ≤ c / 10 := Int.ediv_nonneg nonneg (by omega)
  obtain ⟨i, increment, bits, lower, upper⟩ :=
    increment_eval (c % 10) (c / 10) r d mlow mhigh klow positive rn rd
  have error : (c / 10 + i) * 10 * d - (c * d + r) = (10 * i - c % 10) * d - r := by
    have := round_error (c / 10) (c % 10) i d r
    rw [parts] at this
    exact this
  obtain ⟨p, hp⟩ : ∃ p, (10 : Int) ^ 34 = p := ⟨_, rfl⟩
  have ten : (10 : Int) ^ 35 = p * 10 := by rw [← hp]; rfl
  have kbelow : c / 10 < p := by omega
  have bits' : 0 ≤ i ∧ i ≤ 1 := by omega
  by_cases carry : c / 10 + i = p
  · refine ⟨10 ^ 33, 2, ?_, by simp, by simp, by simp, ?_, ?_⟩
    · simp [Elixir.Money.Arithmetic.«round_half_even/4», unit, top, divided, remainder,
        increment, hp, carry]
      exact ⟨by rw [← hp]; rfl, by omega⟩
    all_goals
      have hundred : (10 : Int) ^ 33 * 10 ^ (2 : Int).toNat * d = (c / 10 + i) * 10 * d := by
        rw [carry, ← hp]; grind
      rw [hundred, error]
      simp
      omega
  · refine ⟨c / 10 + i, 1, ?_, by simp, by omega, by omega, ?_, ?_⟩
    · simp [Elixir.Money.Arithmetic.«round_half_even/4», unit, top, divided, remainder,
        increment, hp, carry]
      done
    all_goals
      simp only [show (1 : Int).toNat = 1 by rfl, Int.pow_one]
      rw [error]
      omega

/-- `trailing_zeros/2` counts, onto `k`, zeros that divide a positive
integer. -/
theorem trailing_zeros_eval (n : Nat) : ∀ k : Int, 0 < n →
    ∃ t : Nat, Elixir.Money.Arithmetic.«trailing_zeros/2» (.integer n) (.integer k) =
      .ok (.integer (k + t)) ∧ 10 ^ t ∣ n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro k positive
    by_cases zero : n % 10 = 0
    · obtain ⟨t, step, divides⟩ := ih (n / 10) (by omega) (k + 1) (by omega)
      refine ⟨t + 1, ?_, ?_⟩
      · rw [Elixir.Money.Arithmetic.«trailing_zeros/2».eq_def]
        have cast : ((n / 10 : Nat) : Int) = (n : Int) / 10 := by omega
        rw [cast] at step
        have zero' : (n : Int) % 10 = 0 := by omega
        simp [zero', positive, step]
        omega
      · rw [Nat.pow_succ]
        have tens : n = n / 10 * 10 := by omega
        rw [tens]
        exact Nat.mul_dvd_mul_right divides 10
    · refine ⟨0, ?_, by simp⟩
      rw [Elixir.Money.Arithmetic.«trailing_zeros/2».eq_def]
      have zero' : ¬ (n : Int) % 10 = 0 := by omega
      simp [zero', positive]

/-- An integer from `10^k` to below `10^(k+1)` has `k + 1` digits. -/
theorem digitsOf_between (n : Int) (k : Nat) (low : 10 ^ k ≤ n) (high : n < 10 ^ (k + 1)) :
    digitsOf n = k + 1 := by
  have positive : 0 < n := Int.lt_of_lt_of_le (Int.pow_pos (by omega)) low
  have cast : ((n.toNat : Nat) : Int) = n := Int.toNat_of_nonneg (by omega)
  obtain ⟨lower, upper⟩ := numDigits_bounds n.toNat (by omega)
  have low' : 10 ^ k ≤ n.toNat := by
    have := low; rw [← cast] at this; exact_mod_cast this
  have high' : n.toNat < 10 ^ (k + 1) := by
    have := high; rw [← cast] at this; exact_mod_cast this
  have first := (Nat.pow_lt_pow_iff_right (by omega : 1 < 10)).mp
    (Nat.lt_of_le_of_lt low' upper)
  have second := (Nat.pow_lt_pow_iff_right (by omega : 1 < 10)).mp
    (Nat.lt_of_le_of_lt lower high')
  simp [digitsOf, Int.ne_of_gt positive]
  omega

/-- A non-negative integer below `10^k`, for `k ≥ 1`, has at most `k` digits. -/
theorem digitsOf_at_most (n : Int) (k : Nat) (nonneg : 0 ≤ n) (high : n < 10 ^ k)
    (one : 1 ≤ k) : digitsOf n ≤ k := by
  by_cases zero : n = 0
  · simp [digitsOf, zero]; omega
  · have cast : ((n.toNat : Nat) : Int) = n := Int.toNat_of_nonneg nonneg
    obtain ⟨lower, upper⟩ := numDigits_bounds n.toNat (by omega)
    have high' : n.toNat < 10 ^ k := by
      have := high; rw [← cast] at this; exact_mod_cast this
    have below := (Nat.pow_lt_pow_iff_right (by omega : 1 < 10)).mp
      (Nat.lt_of_le_of_lt lower high')
    simp [digitsOf, zero]
    omega

/-- `remainder != 0` is `beyondOf remainder`. -/
theorem beyond_eval (r : Int) :
    Erlang.erlang.«/=/2» (.integer r) (.integer 0) = .ok (beyondOf r) := by
  by_cases zero : r = 0 <;> simp [beyondOf, zero, Lynx.Term.false, Lynx.Term.true]

/-- `round_to_precision/3` drops one digit of a 35-digit coefficient. -/
theorem round_to_precision_round (c e : Int) (beyond : Term) (low : 10 ^ 34 ≤ c)
    (high : c < 10 ^ 35) :
    Elixir.Money.Arithmetic.«round_to_precision/3» (.integer c) (.integer e) beyond =
      Elixir.Money.Arithmetic.«round_half_even/4» (.integer c) (.integer e) (.integer 1)
        beyond := by
  have count := digit_count_eval c (by omega)
  rw [digitsOf_between c 34 low high] at count
  simp [Elixir.Money.Arithmetic.«round_to_precision/3», count]

/-- `round_to_precision/3` keeps a coefficient of at most 34 digits. -/
theorem round_to_precision_keep (c e : Int) (beyond : Term) (nonneg : 0 ≤ c)
    (high : c < 10 ^ 34) :
    Elixir.Money.Arithmetic.«round_to_precision/3» (.integer c) (.integer e) beyond =
      .ok (.tuple #[.integer c, .integer e]) := by
  have count := digit_count_eval c nonneg
  have most := digitsOf_at_most c 34 nonneg high (by omega)
  have drop : ¬ (34 : Int) < (digitsOf c : Int) := by omega
  simp [Elixir.Money.Arithmetic.«round_to_precision/3», count, drop]

/-- `exact_digits/3` then `round_to_precision/3` round a 35-digit quotient
`D` with remainder `r` over `d` to at most 34 digits within half a unit of
the last kept digit, `W` digits dropped in all. -/
theorem digits_round_eval (D r d sh e : Int) (low : 10 ^ 34 ≤ D) (high : D < 10 ^ 35)
    (positive : 0 < d) (rn : 0 ≤ r) (rd : r < d) :
    ∃ c sh' q W : Int,
      Elixir.Money.Arithmetic.«exact_digits/3» (.integer D) (.integer r) (.integer sh) =
        .ok (.tuple #[.integer c, .integer sh']) ∧
      Elixir.Money.Arithmetic.«round_to_precision/3» (.integer c) (.integer (e - sh'))
        (beyondOf r) = .ok (.tuple #[.integer q, .integer (e - sh + W)]) ∧
      0 ≤ W ∧ 0 ≤ q ∧ q < 10 ^ 34 ∧
      -(10 ^ W.toNat * d) ≤ 2 * (q * 10 ^ W.toNat * d - (D * d + r)) ∧
      2 * (q * 10 ^ W.toNat * d - (D * d + r)) ≤ 10 ^ W.toNat * d := by
  obtain ⟨q, w, rounded, steps, qlow, qhigh, lower, upper⟩ :=
    round_one_eval D (e - sh) r d (by omega) high positive rn rd
  have rounding := round_to_precision_round D (e - sh) (beyondOf r) low high
  by_cases kept : r ≠ 0 ∨ sh < 0
  · refine ⟨D, sh, q, w, ?_, ?_, by omega, qlow, qhigh, lower, upper⟩
    · by_cases zero : r = 0
      · have negative : sh < 0 := by omega
        simp [Elixir.Money.Arithmetic.«exact_digits/3», Lynx.Except.orElse, zero,
          negative]
      · simp [Elixir.Money.Arithmetic.«exact_digits/3», Lynx.Except.orElse, zero]
    · rw [rounding, rounded]
  · have zero : r = 0 := by omega
    have shift : 0 ≤ sh := by omega
    subst zero
    obtain ⟨t, zeros, divides⟩ := trailing_zeros_eval D.toNat 0 (by omega)
    have cast : ((D.toNat : Nat) : Int) = D := Int.toNat_of_nonneg (by omega)
    rw [cast] at zeros
    obtain ⟨k, hk⟩ : ∃ k : Nat, min (t : Int) sh = k := ⟨(min (t : Int) sh).toNat, by omega⟩
    have kt : k ≤ t := by omega
    have power := pow_ten (k : Int) (by omega)
    simp only [Int.toNat_natCast] at power
    have nonzero : (10 : Int) ^ k ≠ 0 := Int.ne_of_gt (Int.pow_pos (by omega))
    have divided := Erlang.erlang.«div/2_nonneg» D (10 ^ k) (by omega) nonzero
    have dvd : (10 : Int) ^ k ∣ D := by
      have natural := Int.natCast_dvd_natCast.mpr (Nat.dvd_trans (Nat.pow_dvd_pow 10 kt) divides)
      rw [cast] at natural
      simpa using natural
    obtain ⟨c, hc⟩ := dvd
    have quotient : D / 10 ^ k = c := by
      rw [hc]
      exact Int.mul_ediv_cancel_left c nonzero
    have stays : ¬ sh < 0 := by omega
    have exact : Elixir.Money.Arithmetic.«exact_digits/3» (.integer D) (.integer 0) (.integer sh) =
        .ok (.tuple #[.integer c, .integer (sh - k)]) := by
      simp [Elixir.Money.Arithmetic.«exact_digits/3», Lynx.Except.orElse, zeros, hk, power,
        divided, quotient, stays]
    by_cases none : k = 0
    · subst none
      have same : c = D := by simp at hc; omega
      subst same
      refine ⟨c, sh, q, w, by simpa using exact, by rw [rounding, rounded], by omega, qlow,
        qhigh, lower, upper⟩
    · have tens : (10 : Int) ^ k = 10 * 10 ^ (k - 1) := by
        rw [← Int.pow_succ']
        congr 1
        omega
      have one : 1 ≤ (10 : Int) ^ (k - 1) := Int.pow_pos (by omega)
      have cpos : 0 ≤ c := by
        rw [← quotient]
        exact Int.ediv_nonneg (by omega) (Int.le_of_lt (Int.pow_pos (by omega)))
      have grows := Int.mul_le_mul_of_nonneg_right one cpos
      have scaled : D = 10 * (10 ^ (k - 1) * c) := by
        rw [hc, tens, Int.mul_assoc]
      obtain ⟨p, hp⟩ : ∃ p, (10 : Int) ^ 34 = p := ⟨_, rfl⟩
      have ten : (10 : Int) ^ 35 = p * 10 := by rw [← hp]; rfl
      have small : c < 10 ^ 34 := by omega
      have keep := round_to_precision_keep c (e - (sh - k)) (beyondOf 0) cpos small
      have product : c * 10 ^ k * d = D * d := by
        rw [hc]
        grind
      have weight : 0 ≤ 10 ^ k * d := Int.mul_nonneg (Int.le_of_lt (Int.pow_pos (by omega)))
        (by omega)
      refine ⟨c, sh - k, c, k, exact, ?_, by omega, cpos, small, ?_, ?_⟩
      · have moved : e - (sh - (k : Int)) = e - sh + k := by omega
        rw [keep, moved]
      all_goals
        simp only [Int.toNat_natCast]
        rw [product]
        omega

/-- A positive integer lies between the powers of ten its `digitsOf` gives. -/
theorem digitsOf_bounds (n : Int) (positive : 0 < n) :
    1 ≤ digitsOf n ∧ 10 ^ (digitsOf n - 1) ≤ n ∧ n < 10 ^ digitsOf n := by
  have cast : ((n.toNat : Nat) : Int) = n := Int.toNat_of_nonneg (by omega)
  obtain ⟨lower, upper⟩ := numDigits_bounds n.toNat (by omega)
  have zero : n ≠ 0 := by omega
  simp only [digitsOf, zero, ite_false]
  refine ⟨?_, ?_, ?_⟩
  · rcases Nat.eq_zero_or_pos (numDigits n.toNat) with h | h
    · rw [h] at upper; simp at upper; omega
    · exact h
  · rw [← cast]; exact_mod_cast lower
  · rw [← cast]; exact_mod_cast upper

/-- Scaling `n`, between `10^(k-1)` and `10^k`, by `10^j` puts it between
`10^(k+j-1)` and `10^(k+j)`. -/
theorem power_bounds (n : Int) (k j : Nat) (one : 1 ≤ k) (low : 10 ^ (k - 1) ≤ n)
    (high : n < 10 ^ k) : 10 ^ (k + j - 1) ≤ n * 10 ^ j ∧ n * 10 ^ j < 10 ^ (k + j) := by
  have weight : (0 : Int) < 10 ^ j := Int.pow_pos (by omega)
  constructor
  · rw [show k + j - 1 = (k - 1) + j by omega, Int.pow_add]
    exact Int.mul_le_mul_of_nonneg_right low (Int.le_of_lt weight)
  · rw [Int.pow_add]
    exact Int.mul_lt_mul_of_pos_right high weight

/-- `align/2` scales a positive dividend and divisor by powers of ten so that
the divisor is at most the dividend and the dividend below ten divisors. -/
theorem align_eval (a b : Int) (pa : 0 < a) (pb : 0 < b) :
    ∃ p s : Nat, Elixir.Money.Arithmetic.«align/2» (.integer a) (.integer b) =
        .ok (.tuple #[.integer (a * 10 ^ p), .integer (b * 10 ^ s), .integer ((p : Int) - s)]) ∧
      b * 10 ^ s ≤ a * 10 ^ p ∧ a * 10 ^ p < 10 * (b * 10 ^ s) := by
  obtain ⟨oneA, lowA, highA⟩ := digitsOf_bounds a pa
  obtain ⟨oneB, lowB, highB⟩ := digitsOf_bounds b pb
  have countA := digit_count_eval a (by omega)
  have countB := digit_count_eval b (by omega)
  by_cases order : digitsOf a ≤ digitsOf b
  · have power := pow_ten ((digitsOf b : Int) - digitsOf a) (by omega)
    rw [show ((digitsOf b : Int) - digitsOf a).toNat = digitsOf b - digitsOf a by omega] at power
    obtain ⟨low, high⟩ := power_bounds a (digitsOf a) (digitsOf b - digitsOf a) oneA lowA highA
    rw [show digitsOf a + (digitsOf b - digitsOf a) = digitsOf b by omega] at low high
    have cast : ((digitsOf b - digitsOf a : Nat) : Int) = digitsOf b - digitsOf a := by omega
    obtain ⟨P, hP⟩ : ∃ P, (10 : Int) ^ (digitsOf b - 1) = P := ⟨_, rfl⟩
    have ten : (10 : Int) ^ digitsOf b = P * 10 := by
      rw [← hP, ← Int.pow_succ]
      congr 1
      omega
    rw [hP] at low lowB
    rw [ten] at highB
    by_cases less : a * 10 ^ (digitsOf b - digitsOf a) < b
    · refine ⟨digitsOf b - digitsOf a + 1, 0, ?_, ?_, ?_⟩
      · rw [Int.pow_succ, ← Int.mul_assoc]
        simp [Elixir.Money.Arithmetic.«align/2», countA, countB, order, power, less, cast]
      all_goals
        rw [Int.pow_succ, ← Int.mul_assoc]
        simp only [Int.pow_zero, Int.mul_one]
        omega
    · refine ⟨digitsOf b - digitsOf a, 0, ?_, ?_, ?_⟩
      · simp [Elixir.Money.Arithmetic.«align/2», countA, countB, order, power, less, cast]
      all_goals
        simp only [Int.pow_zero, Int.mul_one]
        omega
  · have power := pow_ten (-((digitsOf b : Int) - digitsOf a)) (by omega)
    rw [show (-((digitsOf b : Int) - digitsOf a)).toNat = digitsOf a - digitsOf b by omega]
      at power
    obtain ⟨low, high⟩ := power_bounds b (digitsOf b) (digitsOf a - digitsOf b) oneB lowB highB
    rw [show digitsOf b + (digitsOf a - digitsOf b) = digitsOf a by omega] at low high
    have cast : ((digitsOf a - digitsOf b : Nat) : Int) = digitsOf a - digitsOf b := by omega
    obtain ⟨P, hP⟩ : ∃ P, (10 : Int) ^ (digitsOf a - 1) = P := ⟨_, rfl⟩
    have ten : (10 : Int) ^ digitsOf a = P * 10 := by
      rw [← hP, ← Int.pow_succ]
      congr 1
      omega
    rw [hP] at low lowA
    rw [ten] at highA
    by_cases less : a < b * 10 ^ (digitsOf a - digitsOf b)
    · refine ⟨1, digitsOf a - digitsOf b, ?_, ?_, ?_⟩
      · simp [Elixir.Money.Arithmetic.«align/2», countA, countB, order, power, less, cast]
        omega
      all_goals
        simp only [Int.pow_one]
        omega
    · refine ⟨0, digitsOf a - digitsOf b, ?_, ?_, ?_⟩
      · simp [Elixir.Money.Arithmetic.«align/2», countA, countB, order, power, less, cast]
        omega
      all_goals
        simp only [Int.pow_zero, Int.mul_one]
        omega

/-- `quotient/4` divides a non-negative coefficient by a positive one to at
most 34 digits, within half a unit of the last kept digit: both are compared
as integers at an exponent `B` at most the quotient's and the ideal's. -/
theorem quotient_eval (sg a b ideal : Int) (nonneg : 0 ≤ a) (pb : 0 < b) :
    ∃ q x B : Int, Elixir.Money.Arithmetic.«quotient/4» (.integer sg) (.integer a) (.integer b)
        (.integer ideal) =
        Elixir.Money.Arithmetic.«result/3» (.integer sg) (.integer q) (.integer x) ∧
      0 ≤ q ∧ q < 10 ^ 34 ∧ B ≤ x ∧ B ≤ ideal ∧
      -(b * 10 ^ (x - B).toNat) ≤ 2 * (q * b * 10 ^ (x - B).toNat - a * 10 ^ (ideal - B).toNat) ∧
      2 * (q * b * 10 ^ (x - B).toNat - a * 10 ^ (ideal - B).toNat) ≤ b * 10 ^ (x - B).toNat := by
  by_cases zero : a = 0
  · subst zero
    refine ⟨0, ideal, ideal, ?_, by omega, by decide, by omega, by omega, ?_, ?_⟩
    · simp [Elixir.Money.Arithmetic.«quotient/4»]
    all_goals simp; omega
  · obtain ⟨p, s, aligned, lo, hi⟩ := align_eval a b (by omega) pb
    have spos : (0 : Int) < 10 ^ s := Int.pow_pos (by omega)
    have ppos : (0 : Int) < 10 ^ p := Int.pow_pos (by omega)
    have divisor : 0 < b * 10 ^ s := Int.mul_pos pb spos
    have top := pow_ten 34 (by omega)
    obtain ⟨T, hT⟩ : ∃ T, (10 : Int) ^ 34 = T := ⟨_, rfl⟩
    have tpos : 0 < T := by rw [← hT]; exact Int.pow_pos (by omega)
    have ten : (10 : Int) ^ 35 = 10 * T := by rw [← hT]; rfl
    have scaled_nonneg : 0 ≤ a * 10 ^ p * T :=
      Int.mul_nonneg (Int.mul_nonneg nonneg (Int.le_of_lt ppos)) (Int.le_of_lt tpos)
    have divided := Erlang.erlang.«div/2_nonneg» (a * 10 ^ p * T) (b * 10 ^ s) scaled_nonneg
      (by omega)
    have remainder := Erlang.erlang.«rem/2_nonneg» (a * 10 ^ p * T) (b * 10 ^ s)
      scaled_nonneg (by omega)
    have parts := Int.emod_add_mul_ediv (a * 10 ^ p * T) (b * 10 ^ s)
    have rn : 0 ≤ (a * 10 ^ p * T) % (b * 10 ^ s) := Int.emod_nonneg _ (by omega)
    have rd : (a * 10 ^ p * T) % (b * 10 ^ s) < b * 10 ^ s := Int.emod_lt_of_pos _ divisor
    have low : 10 ^ 34 ≤ (a * 10 ^ p * T) / (b * 10 ^ s) := by
      rw [hT, Int.le_ediv_iff_mul_le divisor, Int.mul_comm T]
      exact Int.mul_le_mul_of_nonneg_right lo (Int.le_of_lt tpos)
    have high : (a * 10 ^ p * T) / (b * 10 ^ s) < 10 ^ 35 := by
      rw [ten, Int.ediv_lt_iff_lt_mul divisor]
      have := Int.mul_lt_mul_of_pos_right hi tpos
      grind
    obtain ⟨c, sh', q, W, exact, rounded, wnonneg, qlow, qhigh, lower, upper⟩ :=
      digits_round_eval _ _ _ ((p : Int) - s + 34) ideal low high divisor rn rd
    refine ⟨q, ideal - ((p : Int) - s + 34) + W, ideal - p - 34, ?_, qlow, qhigh, by omega,
      by omega, ?_, ?_⟩
    · unfold Elixir.Money.Arithmetic.«quotient/4»
      split
      · rename_i heq; simp at heq; omega
      · unfold beyondOf at rounded
        simp [aligned, top, hT, divided, remainder, exact, rounded]
    all_goals
      rw [show (ideal - ((p : Int) - s + 34) + W - (ideal - p - 34)).toNat = s + W.toNat by omega,
        show (ideal - (ideal - p - 34)).toNat = p + 34 by omega, Int.pow_add, Int.pow_add, hT]
      have e1 : b * (10 ^ s * 10 ^ W.toNat) = 10 ^ W.toNat * (b * 10 ^ s) := by grind
      have e2 : q * b * (10 ^ s * 10 ^ W.toNat) = q * 10 ^ W.toNat * (b * 10 ^ s) := by grind
      have e3 : a * (10 ^ p * T) = a * 10 ^ p * T / (b * 10 ^ s) * (b * 10 ^ s) +
          a * 10 ^ p * T % (b * 10 ^ s) := by grind
      rw [e1, e2, e3]
      omega

theorem decimal_keys_struct_coef (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "coef"] (decimalTerm s c e) =
      [.atom "Elixir.Decimal", .integer c] := by
  simp [Term.getMapKeys, decimalTerm]

/-- `div/2` of two finite decimals in range, the divisor non-zero, is
`quotient/4` of their coefficients at the difference of their exponents. -/
theorem div_eval (sa ca ea sb cb eb : Int) (signed_a : sa = 1 ∨ sa = -1) (nonneg_a : 0 ≤ ca)
    (low_a : -6176 ≤ ea) (high_a : ea ≤ 6144) (signed_b : sb = 1 ∨ sb = -1) (positive : 0 < cb)
    (low_b : -6176 ≤ eb) (high_b : eb ≤ 6144) :
    Elixir.Money.Arithmetic.«div/2» (decimalTerm sa ca ea) (decimalTerm sb cb eb) =
      Elixir.Money.Arithmetic.«quotient/4» (.integer (sa * sb)) (.integer ca) (.integer cb)
        (.integer (ea - eb)) := by
  have left := check_operand_eval sa ca ea signed_a nonneg_a low_a high_a
  have right := check_operand_eval sb cb eb signed_b (by omega) low_b high_b
  have nonzero : cb ≠ 0 := by omega
  have divisor : Elixir.Money.Arithmetic.«check_divisor/1» (decimalTerm sb cb eb) =
      .ok (.atom "ok") := by
    simp [Elixir.Money.Arithmetic.«check_divisor/1», decimal_keys_struct_coef, nonzero]
  simp [Elixir.Money.Arithmetic.«div/2», decimal_keys_all, left, right, divisor]

/-- `result/3` builds a decimal for an exponent in range. -/
theorem result_ok (s q x : Int) (low : -6176 ≤ x) (high : x ≤ 6144) :
    Elixir.Money.Arithmetic.«result/3» (.integer s) (.integer q) (.integer x) =
      .ok (.tuple #[.atom "ok", decimalTerm s q x]) := by
  simp [Elixir.Money.Arithmetic.«result/3», low, high]
  rfl

/-- `result/3` refuses an exponent out of range. -/
theorem result_error (s q x : Int) (range : ¬ (-6176 ≤ x ∧ x ≤ 6144)) :
    Elixir.Money.Arithmetic.«result/3» (.integer s) (.integer q) (.integer x) =
      .ok (.tuple #[.atom "error", .atom "exponent_out_of_range"]) := by
  by_cases low : -6176 ≤ x
  · have high : ¬ x ≤ 6144 := by omega
    simp [Elixir.Money.Arithmetic.«result/3», low, high]
  · simp [Elixir.Money.Arithmetic.«result/3», low]

/-- Twice an error within one unit at exponent `B` stays within one unit at a
higher exponent `L` at most both values' exponents. -/
theorem scale_down (U V W X Y L B : Int) (below : B ≤ L) (lx : L ≤ X) (ly : L ≤ Y)
    (lower : -(W * 10 ^ (X - B).toNat) ≤
      2 * (U * 10 ^ (X - B).toNat - V * 10 ^ (Y - B).toNat))
    (upper : 2 * (U * 10 ^ (X - B).toNat - V * 10 ^ (Y - B).toNat) ≤ W * 10 ^ (X - B).toNat) :
    -(W * 10 ^ (X - L).toNat) ≤ 2 * (U * 10 ^ (X - L).toNat - V * 10 ^ (Y - L).toNat) ∧
      2 * (U * 10 ^ (X - L).toNat - V * 10 ^ (Y - L).toNat) ≤ W * 10 ^ (X - L).toNat := by
  have positive : (0 : Int) < 10 ^ (L - B).toNat := Int.pow_pos (by omega)
  have xs : (10 : Int) ^ (X - B).toNat = 10 ^ (X - L).toNat * 10 ^ (L - B).toNat := by
    rw [← Int.pow_add]; congr 1; omega
  have ys : (10 : Int) ^ (Y - B).toNat = 10 ^ (Y - L).toNat * 10 ^ (L - B).toNat := by
    rw [← Int.pow_add]; congr 1; omega
  rw [xs, ys] at lower upper
  constructor
  · apply Int.le_of_mul_le_mul_right _ positive
    grind
  · apply Int.le_of_mul_le_mul_right _ positive
    grind

end Elixir.Money.RoundingLawsTest
