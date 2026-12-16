module

public import Elixir.Money.RoundingLawsTest
public import SplittingLemmas

@[expose] public section

/-!
Lemmas for the law P1 of the group "rounding" of `Money.RoundingLawsTest`,
about `Money.Rounding.put_fraction_decimal/3`, the core of
`Money.put_fraction/2`.

`wholeOf` is the magnitude of a decimal's integer part, truncated towards
zero, and `whole_bounds` shows it is the largest whole number no greater than
the magnitude.
-/

open Lynx
open Elixir.Money.Rounding

namespace Elixir.Money.RoundingLawsTest

/-- The magnitude of the integer part of `c × 10^e`, truncated towards zero. -/
def wholeOf (c e : Int) : Int :=
  if 0 ≤ e then c * 10 ^ e.toNat else c / 10 ^ (-e).toNat

/-- `whole_part/1` of a finite decimal with an exponent in range. -/
theorem whole_eval (s c e : Int) (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c)
    (low : -6176 ≤ e) (high : e ≤ 6144) :
    «whole_part/1» (decimalTerm s c e) =
      .ok (.tuple #[.atom "ok", .integer s, .integer (wholeOf c e)]) := by
  have keys := decimal_keys_all s c e
  by_cases positive : 0 ≤ e
  · have power := pow_ten e positive
    rcases signed with rfl | rfl <;>
      simp [«whole_part/1», keys, nonneg, positive, high, power, wholeOf]
  · have power := pow_ten (-e) (by omega)
    have divided := Erlang.erlang.«div/2_nonneg» c (10 ^ (-e).toNat) nonneg
      (Int.ne_of_gt (Int.pow_pos (by omega)))
    have negative : e < 0 := by omega
    have strict : Erlang.erlang.«=:=/2» (.atom "false") (.atom "true") = .ok (.atom "false") := by
      simp [Erlang.erlang.«=:=/2», Term.false]
    rcases signed with rfl | rfl <;>
      simp [«whole_part/1», keys, nonneg, positive, negative, low, power, divided, strict, wholeOf]

/-- `put_fraction_decimal/3` of a finite decimal in range and a fraction that
fits the digits. -/
theorem put_fraction_eval (s c e d f : Int) (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c)
    (low : -6176 ≤ e) (high : e ≤ 6144) (digits : 0 ≤ d) (positive : 0 ≤ f)
    (small : f < 10 ^ d.toNat) :
    «put_fraction_decimal/3» (decimalTerm s c e) (.integer d) (.integer f) =
      .ok (.tuple #[.atom "ok", decimalTerm s (wholeOf c e * 10 ^ d.toNat + f) (-d)]) := by
  have power := pow_ten d digits
  have whole := whole_eval s c e signed nonneg low high
  simp [«put_fraction_decimal/3», «put_fraction_whole/4», power, whole, digits, positive, small]
  rfl

/-- The truncated integer part is the largest whole number no greater than the
magnitude, compared at the smaller of the exponent and 0. -/
theorem whole_bounds (c e : Int) :
    wholeOf c e * 10 ^ (-min e 0).toNat ≤ c * 10 ^ (e - min e 0).toNat ∧
      c * 10 ^ (e - min e 0).toNat < (wholeOf c e + 1) * 10 ^ (-min e 0).toNat := by
  by_cases positive : 0 ≤ e
  · rw [Int.min_eq_right positive]
    simp [wholeOf, positive]
    omega
  · have negative : e < 0 := by omega
    rw [Int.min_eq_left (by omega)]
    have power : (0 : Int) < 10 ^ (-e).toNat := Int.pow_pos (by omega)
    simp only [wholeOf, positive, ite_false, Int.sub_self, Int.toNat_zero, Int.pow_zero,
      Int.mul_one]
    exact ⟨Int.ediv_mul_le c (Int.ne_of_gt power), Int.lt_ediv_add_one_mul_self c power⟩

/-- The truncated integer part of a non-negative magnitude is non-negative. -/
theorem whole_nonneg (c e : Int) (nonneg : 0 ≤ c) : 0 ≤ wholeOf c e := by
  unfold wholeOf
  split
  · exact Int.mul_nonneg nonneg (Int.le_of_lt (Int.pow_pos (by omega)))
  · exact Int.ediv_nonneg nonneg (Int.le_of_lt (Int.pow_pos (by omega)))

/-- A whole part and a fraction below the scale come back from the quotient and
remainder by the scale. -/
theorem split_scaled (w f p : Int) (positive : 0 ≤ f) (small : f < p) :
    (w * p + f) / p = w ∧ (w * p + f) % p = f := by
  have nonzero : p ≠ 0 := by omega
  constructor
  · rw [Int.add_comm, Int.add_mul_ediv_right _ _ nonzero, Int.ediv_eq_zero_of_lt positive small]
    simp
  · rw [Int.add_comm, Int.add_mul_emod_self_right, Int.emod_eq_of_lt positive small]

end Elixir.Money.RoundingLawsTest
