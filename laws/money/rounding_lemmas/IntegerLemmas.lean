module

public import Elixir.Money.RoundingLawsTest
public import SplittingLemmas

@[expose] public section

/-!
Lemmas for the laws E1 and E2 of the group "rounding" of
`Money.RoundingLawsTest`, about `Money.Rounding.integer_exp_decimal/4`, the
core of `Money.to_integer_exp/2`.

`strip_eval` shows `strip_zeros/4` keeps the value of a coefficient and
exponent while it moves the exponent up to its limit, and `sub_eval` that
`Money.Arithmetic.sub/2` subtracts two finite decimals exactly.
-/

open Lynx
open Elixir.Money.Rounding

namespace Elixir.Money.RoundingLawsTest

/-- `strip_zeros/4` keeps the value: the coefficient it starts from is the one
it ends with times ten to the exponents it moved, and it moves no further
than the limit. -/
theorem strip_eval (k : Nat) : ∀ (s c e l : Int), (l - e).toNat = k → 0 ≤ c →
    ∃ c' e', «strip_zeros/4» (.integer s) (.integer c) (.integer e) (.integer l) =
        .ok (decimalTerm s c' e') ∧
      c = c' * 10 ^ (e' - e).toNat ∧ e ≤ e' ∧ e' ≤ max e l ∧ 0 ≤ c' := by
  induction k with
  | zero =>
    intro s c e l distance nonneg
    have above : ¬ e < l := by omega
    refine ⟨c, e, ?_, by simp, by omega, by omega, nonneg⟩
    rw [«strip_zeros/4»]
    by_cases same : e = l <;>
      simp [Lynx.Except.andAlso, Erlang.erlang.«</2», compare, compareOfLessAndEq, above, same,
        decimalTerm]
  | succ k ih =>
    intro s c e l distance nonneg
    have below : e < l := by omega
    rw [«strip_zeros/4»]
    have tmod : c.tmod 10 = c % 10 := Int.tmod_eq_emod_of_nonneg nonneg
    have tdiv : c.tdiv 10 = c / 10 := Int.tdiv_eq_ediv_of_nonneg nonneg
    by_cases ten : c % 10 = 0
    · obtain ⟨c', e', strip, scaled, low, high, kept⟩ :=
        ih s (c / 10) (e + 1) l (by omega) (Int.ediv_nonneg nonneg (by decide))
      refine ⟨c', e', ?_, ?_, by omega, by omega, kept⟩
      · simp [Lynx.Except.andAlso, Erlang.erlang.«</2», compare, compareOfLessAndEq, below,
          Erlang.erlang.«rem/2», Erlang.erlang.«==/2», Erlang.erlang.«div/2», tmod, tdiv, ten,
          strip]
      · have whole : c = 10 * (c / 10) := by omega
        have moved : (e' - e).toNat = (e' - (e + 1)).toNat + 1 := by omega
        rw [whole, scaled, moved, Int.pow_succ]
        simp [Int.mul_comm, Int.mul_left_comm]
    · refine ⟨c, e, ?_, by simp, by omega, by omega, nonneg⟩
      have positive : ¬ c % 10 < 0 := by omega
      simp [positive, Lynx.Except.andAlso, Erlang.erlang.«</2», compare, compareOfLessAndEq,
        below, Erlang.erlang.«rem/2», Erlang.erlang.«==/2», tmod, ten, decimalTerm]

/-- `check_operand/1` accepts a finite decimal with an exponent in range. -/
theorem check_operand_eval (s c e : Int) (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c)
    (low : -6176 ≤ e) (high : e ≤ 6144) :
    Elixir.Money.Arithmetic.«check_operand/1» (decimalTerm s c e) = .ok (.atom "ok") := by
  have keys := decimal_keys_all s c e
  rcases signed with rfl | rfl <;>
    simp [Elixir.Money.Arithmetic.«check_operand/1», keys, nonneg, low, high]

/-- `signed_coef/2` scales a decimal to a lower exponent. -/
theorem signed_coef_eval (s c x l : Int) (h : l ≤ x) :
    Elixir.Money.Arithmetic.«signed_coef/2» (decimalTerm s c x) (.integer l) =
      .ok (.integer (s * c * 10 ^ (x - l).toNat)) := by
  have keys := decimal_keys_all s c x
  have power := pow_ten (x - l) (by omega)
  simp [Elixir.Money.Arithmetic.«signed_coef/2», keys, power]

/-- `sum_sign/3` gives a sign whose product with the sum's magnitude is the sum. -/
theorem sum_sign_eval (sum l r : Int) :
    ∃ t, Elixir.Money.Arithmetic.«sum_sign/3» (.integer sum) (.integer l) (.integer r) =
      .ok (.integer t) ∧ (t = 1 ∨ t = -1) ∧ t * sum.natAbs = sum := by
  by_cases zero : sum = 0
  · subst zero
    by_cases both : l = -1 ∧ r = -1
    · obtain ⟨rfl, rfl⟩ := both
      exact ⟨-1, by simp [Elixir.Money.Arithmetic.«sum_sign/3»], by simp, by simp⟩
    · refine ⟨1, ?_, by simp, by simp⟩
      simp only [Elixir.Money.Arithmetic.«sum_sign/3»]
      split
      · simp_all
      · rfl
      · simp_all
  · by_cases negative : sum < 0
    · refine ⟨-1, ?_, by simp, by omega⟩
      simp [Elixir.Money.Arithmetic.«sum_sign/3», zero, negative]
    · refine ⟨1, ?_, by simp, by omega⟩
      simp [Elixir.Money.Arithmetic.«sum_sign/3», zero, negative]

theorem decimal_keys_sign_exp (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "exp", .atom "sign"] (decimalTerm s c e) =
      [.atom "Elixir.Decimal", .integer e, .integer s] := by
  simp [Term.getMapKeys, decimalTerm]

theorem decimal_keys_struct (s c e : Int) :
    Term.getMapKeys [.atom "__struct__"] (decimalTerm s c e) = [.atom "Elixir.Decimal"] := by
  simp [Term.getMapKeys, decimalTerm]

/-- `Money.Arithmetic.sub/2` subtracts two finite decimals in range exactly, at
the smaller exponent. -/
theorem sub_eval (sa ca ea sb cb eb : Int) (signed_a : sa = 1 ∨ sa = -1) (nonneg_a : 0 ≤ ca)
    (low_a : -6176 ≤ ea) (high_a : ea ≤ 6144) (signed_b : sb = 1 ∨ sb = -1) (nonneg_b : 0 ≤ cb)
    (low_b : -6176 ≤ eb) (high_b : eb ≤ 6144) :
    ∃ t, Elixir.Money.Arithmetic.«sub/2» (decimalTerm sa ca ea) (decimalTerm sb cb eb) =
        .ok (.tuple #[.atom "ok", decimalTerm t
          (sa * ca * 10 ^ (ea - min ea eb).toNat - sb * cb * 10 ^ (eb - min ea eb).toNat).natAbs
          (min ea eb)]) ∧ (t = 1 ∨ t = -1) ∧
      t * (sa * ca * 10 ^ (ea - min ea eb).toNat - sb * cb * 10 ^ (eb - min ea eb).toNat).natAbs =
        sa * ca * 10 ^ (ea - min ea eb).toNat - sb * cb * 10 ^ (eb - min ea eb).toNat := by
  have negated : sb = 1 ∨ sb = -1 → -sb = 1 ∨ -sb = -1 := by omega
  obtain ⟨t, signed, signed_t, product⟩ := sum_sign_eval
    (sa * ca * 10 ^ (ea - min ea eb).toNat + -sb * cb * 10 ^ (eb - min ea eb).toNat) sa (-sb)
  have same : sa * ca * 10 ^ (ea - min ea eb).toNat - sb * cb * 10 ^ (eb - min ea eb).toNat =
      sa * ca * 10 ^ (ea - min ea eb).toNat + -sb * cb * 10 ^ (eb - min ea eb).toNat := by
    simp [Int.sub_eq_add_neg, Int.neg_mul]
  rw [same]
  refine ⟨t, ?_, signed_t, product⟩
  have left := check_operand_eval sa ca ea signed_a nonneg_a low_a high_a
  have right := check_operand_eval (-sb) cb eb (negated signed_b) nonneg_b low_b high_b
  have scaled_a := signed_coef_eval sa ca ea (min ea eb) (by omega)
  have scaled_b := signed_coef_eval (-sb) cb eb (min ea eb) (by omega)
  have negated_keys := decimal_keys_sign_exp (-sb) cb eb
  simp only [decimalTerm] at right scaled_b negated_keys
  simp [Elixir.Money.Arithmetic.«sub/2», Elixir.Money.Arithmetic.«add/2», decimal_keys_all,
    decimal_keys_struct, decimal_keys_sign_exp, negated_keys, left, right, scaled_a, scaled_b,
    signed, Erlang.erlang.«abs/1»]
  rfl

theorem decimal_keys_coef_sign (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "sign"] (decimalTerm s c e) =
      [.atom "Elixir.Decimal", .integer c, .integer s] := by
  simp [Term.getMapKeys, decimalTerm]

/-- `strip_zeros/2` of a rounded amount with exponent `-d` keeps its value and
gives an exponent from `-d` to the larger of `-d` and the amount's exponent, or
0 for a zero. -/
theorem strip_rounded_eval (s r d c e : Int) (nonneg : 0 ≤ r) (digits : 0 ≤ d) :
    ∃ r' e', «strip_zeros/2» (decimalTerm s r (-d)) (decimalTerm s c e) =
        .ok (decimalTerm s r' e') ∧
      r = r' * 10 ^ (e' + d).toNat ∧ -d ≤ e' ∧ e' ≤ max 0 (max (-d) e) ∧ 0 ≤ r' := by
  by_cases zero : r = 0
  · subst zero
    refine ⟨0, 0, ?_, by simp, by omega, by omega, by omega⟩
    simp [«strip_zeros/2», decimal_keys_coef_sign]
    rfl
  · obtain ⟨r', e', strip, scaled, low, high, kept⟩ :=
      strip_eval (e - -d).toNat s r (-d) e rfl nonneg
    refine ⟨r', e', ?_, ?_, low, by omega, kept⟩
    · have keys := decimal_keys_coef_sign s r (-d)
      simp [«strip_zeros/2», keys, decimal_keys_all, decimal_keys_exp, strip, zero]
    · rwa [show e' - -d = e' + d by omega] at scaled

/-- `integer_exp_decimal/4` on a finite amount in range and valid arguments: the
rounded coefficient with the amount's sign, and the amount less the rounded
amount, after its zeros are stripped, at the smaller exponent. -/
theorem integer_exp_eval (mode : String) (named : mode ∈ modes) (s c e d i : Int)
    (signed : s = 1 ∨ s = -1) (nonneg : 0 ≤ c) (low : -6176 ≤ e) (high : e ≤ 6144)
    (digits : 0 ≤ d) (wide : d ≤ 6176) (positive : 0 < i) :
    ∃ r' e' t, «integer_exp_decimal/4» (decimalTerm s c e) (.integer d) (.integer i) (.atom mode) =
        .ok (.tuple #[.atom "ok", .tuple #[.integer (s * roundedCoef mode s c e d i),
          decimalTerm t (s * c * 10 ^ (e - min e e').toNat -
            s * r' * 10 ^ (e' - min e e').toNat).natAbs (min e e')]]) ∧
      (t = 1 ∨ t = -1) ∧
      t * (s * c * 10 ^ (e - min e e').toNat - s * r' * 10 ^ (e' - min e e').toNat).natAbs =
        s * c * 10 ^ (e - min e e').toNat - s * r' * 10 ^ (e' - min e e').toNat ∧
      roundedCoef mode s c e d i = r' * 10 ^ (e' + d).toNat ∧ -d ≤ e' := by
  have rounded : «round_decimal/4» (decimalTerm s c e) (.integer d) (.integer i) (.atom mode) =
      .ok (.tuple #[.atom "ok", decimalTerm s (roundedCoef mode s c e d i) (-d)]) :=
    round_decimal_eval mode named s c e d i signed nonneg high digits positive
  obtain ⟨r', e', strip, scaled, above, below, kept⟩ :=
    strip_rounded_eval s (roundedCoef mode s c e d i) d c e
      (rounded_nonneg mode s c e d i nonneg positive) digits
  obtain ⟨t, subtracted, signed_t, product⟩ :=
    sub_eval s c e s r' e' signed nonneg low high signed kept (by omega) (by omega)
  refine ⟨r', e', t, ?_, signed_t, product, scaled, above⟩
  simp [«integer_exp_decimal/4», decimal_keys_coef, decimal_keys_coef_sign, rounded, strip,
    subtracted]

/-- Powers of ten with non-negative integer exponents multiply by adding them. -/
theorem pow_ten_mul (a b : Int) (ha : 0 ≤ a) (hb : 0 ≤ b) :
    (10 : Int) ^ a.toNat * 10 ^ b.toNat = 10 ^ (a + b).toNat := by
  rw [← Int.pow_add]
  congr 1
  omega

/-- E1's arithmetic: the rounded coefficient, in units of `10^-d`, and the
amount less the rounded amount add up to the amount, at the smaller of its
exponent and `-d`. -/
theorem reconstructed (s c e r' e' d : Int) (above : -d ≤ e') :
    s * (r' * 10 ^ (e' + d).toNat) * 10 ^ (-d - min e (-d)).toNat +
        (s * c * 10 ^ (e - min e e').toNat - s * r' * 10 ^ (e' - min e e').toNat) *
          10 ^ (min e e' - min e (-d)).toNat =
      s * c * 10 ^ (e - min e (-d)).toNat := by
  have rounded := pow_ten_mul (e' + d) (-d - min e (-d)) (by omega) (by omega)
  have kept := pow_ten_mul (e - min e e') (min e e' - min e (-d)) (by omega) (by omega)
  have stripped := pow_ten_mul (e' - min e e') (min e e' - min e (-d)) (by omega) (by omega)
  rw [show e' + d + (-d - min e (-d)) = e' - min e (-d) by omega] at rounded
  rw [show e - min e e' + (min e e' - min e (-d)) = e - min e (-d) by omega] at kept
  rw [show e' - min e e' + (min e e' - min e (-d)) = e' - min e (-d) by omega] at stripped
  simp only [Int.sub_mul, Int.mul_assoc, rounded, kept, stripped]
  generalize s * (r' * 10 ^ (e' - min e (-d)).toNat) = moved
  generalize s * (c * 10 ^ (e - min e (-d)).toNat) = whole
  omega

/-- `rem(n, i) == 0` for a positive `i` means `i` divides `n`. -/
theorem divides_of {n i : Int} (positive : 0 < i)
    (h : (do
        let r ← Erlang.erlang.«rem/2» (.integer n) (.integer i)
        Erlang.erlang.«==/2» r (.integer 0)) = .ok (.atom "true")) : i ∣ n := by
  have nonzero : i ≠ 0 := by omega
  simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», nonzero] at h
  exact Int.dvd_of_tmod_eq_zero h

/-- `integer_decimal/2` builds the decimal `Money.from_integer/3` builds. -/
theorem integer_decimal_eval (n d : Int) :
    «integer_decimal/2» (.integer n) (.integer d) =
      .ok (decimalTerm (if n < 0 then -1 else 1) n.natAbs (-d)) := by
  by_cases negative : n < 0
  · have magnitude : (n.natAbs : Int) = -n := by omega
    simp [«integer_decimal/2», negative, magnitude, decimal_eval]
  · have magnitude : (n.natAbs : Int) = n := by omega
    simp [«integer_decimal/2», negative, magnitude, decimal_eval]

/-- E2's arithmetic: an amount that is its own rounding leaves no remainder. -/
theorem remainder_zero (s c r' e' d : Int) (scaled : c = r' * 10 ^ (e' + d).toNat)
    (above : -d ≤ e') :
    s * c * 10 ^ (-d - min (-d) e').toNat - s * r' * 10 ^ (e' - min (-d) e').toNat = 0 := by
  rw [Int.min_eq_left above, show e' - -d = e' + d by omega, scaled]
  simp [Int.mul_assoc]

/-! A1: `Money.Arithmetic.add/2`, `sub/2` and `mult/2` are exact. -/

/-- An operand the A1 laws accept is a triple of a sign, a coefficient and an
exponent in range. -/
theorem operand_of {x : Term} (h : «operand?/1» x = .ok (.atom "true")) :
    ∃ s c e, x = .tuple ⟨[.integer s, .integer c, .integer e]⟩ ∧ (s = 1 ∨ s = -1) ∧ 0 ≤ c ∧
      -6176 ≤ e ∧ e ≤ 6144 := by
  unfold «operand?/1» at h
  split at h
  · simp only [Lynx.Except.andAlso_eq_true] at h
    obtain ⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, el⟩, eh⟩ := h
    obtain ⟨c, rfl⟩ := integer_of ci
    obtain ⟨e, rfl⟩ := integer_of ei
    rcases sign_of signed with rfl | rfl
    · exact ⟨1, c, e, rfl, by simp, ge_of cn, ge_of el, le_of eh⟩
    · exact ⟨-1, c, e, rfl, by simp, ge_of cn, ge_of el, le_of eh⟩
  · simp at h

/-- `elem(triple, 2)` is the triple's last entry. -/
@[simp] theorem third_eval (a b c : Term) :
    Erlang.erlang.«element/2» (.integer 3) (.tuple ⟨[a, b, c]⟩) = .ok c := by
  rfl

/-- `Money.Arithmetic.add/2` adds two finite decimals in range exactly, at the
smaller exponent. -/
theorem add_eval (sa ca ea sb cb eb : Int) (signed_a : sa = 1 ∨ sa = -1) (nonneg_a : 0 ≤ ca)
    (low_a : -6176 ≤ ea) (high_a : ea ≤ 6144) (signed_b : sb = 1 ∨ sb = -1) (nonneg_b : 0 ≤ cb)
    (low_b : -6176 ≤ eb) (high_b : eb ≤ 6144) :
    ∃ t, Elixir.Money.Arithmetic.«add/2» (decimalTerm sa ca ea) (decimalTerm sb cb eb) =
        .ok (.tuple #[.atom "ok", decimalTerm t
          (sa * ca * 10 ^ (ea - min ea eb).toNat + sb * cb * 10 ^ (eb - min ea eb).toNat).natAbs
          (min ea eb)]) ∧ (t = 1 ∨ t = -1) ∧
      t * (sa * ca * 10 ^ (ea - min ea eb).toNat + sb * cb * 10 ^ (eb - min ea eb).toNat).natAbs =
        sa * ca * 10 ^ (ea - min ea eb).toNat + sb * cb * 10 ^ (eb - min ea eb).toNat := by
  obtain ⟨t, signed, signed_t, product⟩ := sum_sign_eval
    (sa * ca * 10 ^ (ea - min ea eb).toNat + sb * cb * 10 ^ (eb - min ea eb).toNat) sa sb
  refine ⟨t, ?_, signed_t, product⟩
  have left := check_operand_eval sa ca ea signed_a nonneg_a low_a high_a
  have right := check_operand_eval sb cb eb signed_b nonneg_b low_b high_b
  have scaled_a := signed_coef_eval sa ca ea (min ea eb) (by omega)
  have scaled_b := signed_coef_eval sb cb eb (min ea eb) (by omega)
  simp [Elixir.Money.Arithmetic.«add/2», decimal_keys_sign_exp, left, right, scaled_a, scaled_b,
    signed, Erlang.erlang.«abs/1»]
  rfl

/-- `Money.Arithmetic.mult/2` multiplies two finite decimals in range exactly
when the product's exponent is in range. -/
theorem mult_eval (sa ca ea sb cb eb : Int) (signed_a : sa = 1 ∨ sa = -1) (nonneg_a : 0 ≤ ca)
    (low_a : -6176 ≤ ea) (high_a : ea ≤ 6144) (signed_b : sb = 1 ∨ sb = -1) (nonneg_b : 0 ≤ cb)
    (low_b : -6176 ≤ eb) (high_b : eb ≤ 6144) (low : -6176 ≤ ea + eb) (high : ea + eb ≤ 6144) :
    Elixir.Money.Arithmetic.«mult/2» (decimalTerm sa ca ea) (decimalTerm sb cb eb) =
      .ok (.tuple #[.atom "ok", decimalTerm (sa * sb) (ca * cb) (ea + eb)]) := by
  have left := check_operand_eval sa ca ea signed_a nonneg_a low_a high_a
  have right := check_operand_eval sb cb eb signed_b nonneg_b low_b high_b
  simp [Elixir.Money.Arithmetic.«mult/2», Elixir.Money.Arithmetic.«result/3», decimal_keys_all,
    left, right, low, high]
  rfl

end Elixir.Money.RoundingLawsTest
