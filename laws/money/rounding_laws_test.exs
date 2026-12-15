defmodule Money.RoundingLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # Laws for `Money.Rounding.round_decimal/4`, the integer core of
  # `Money.round/2`: R1 (totality) and R2 (the shape of the result) of
  # plans/formal-verification.md. The lemmas they use are in
  # `rounding_lemmas/RoundingLemmas.lean`.

  alias Money.Rounding

  # A finite decimal built as a struct, so the law reaches no Decimal code.
  def decimal(sign, coef, exp) do
    %Decimal{sign: sign, coef: coef, exp: exp}
  end

  def mode?(mode) do
    mode in [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]
  end

  # R2: the result keeps the amount's sign, has exactly `digits` fraction
  # digits, and is a non-negative multiple of the increment.
  def shaped?({:ok, %Decimal{sign: sign, coef: coef, exp: exp}}, sign, digits, increment)
      when is_integer(coef) do
    coef >= 0 and rem(coef, increment) == 0 and exp == -digits
  end

  def shaped?(_result, _sign, _digits, _increment) do
    false
  end

  def exponent_error?({:error, :exponent_out_of_range}) do
    true
  end

  def exponent_error?(_result) do
    false
  end

  laws "rounding" do
    postlude ["rounding_lemmas"]

    cutoff &Kernel.inspect/1

    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &Rounding.below_power_of_ten?/2, ~LEAN"partial_fixpoint"

    law round_decimal_shaped(sign, coef, exp, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp <= 6144 and
          is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0 and
          mode?(mode),
      ensures:
        shaped?(
          Rounding.round_decimal(decimal(sign, coef, exp), digits, increment, mode),
          sign,
          digits,
          increment
        ),
      proof: ~LEAN"""
      simp only [«round_decimal_shaped:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, eb⟩, di⟩, dn⟩, ii⟩, ip⟩, moded⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨m, rfl, named⟩ := mode_of moded
      have nonneg := ge_of cn
      have bounded := le_of eb
      have digits := ge_of dn
      have positive := gt_of ip
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have rounded := round_decimal_eval m named s c e d i sign_one nonneg bounded digits positive
      simp only [decimalTerm] at rounded
      have coef_nonneg := rounded_nonneg m s c e d i nonneg positive
      have coef_multiple := rounded_multiple m s c e d i
      have nonzero : i ≠ 0 := by omega
      simp [«round_decimal_shaped:ensures/6», «decimal/3», «shaped?/4», rounded, Lynx.Term.getMapKeys,
        coef_nonneg, coef_multiple, nonzero, Erlang.erlang.«and/2»]
      done
      """

    # R1, past the exponent bound: an amount whose exponent is above 6144,
    # whatever the other arguments, returns an error rather than raising
    # `10` to a power beyond it. With `round_decimal_shaped/6`, which
    # returns `{:ok, decimal}` for every other finite amount and valid
    # arguments, `round_decimal/4` never raises on a finite amount.
    law round_decimal_refuses_large_exponents(sign, coef, exp, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp > 6144,
      ensures:
        exponent_error?(Rounding.round_decimal(decimal(sign, coef, exp), digits, increment, mode)),
      proof: ~LEAN"""
      simp only [«round_decimal_refuses_large_exponents:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, eb⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      have large := gt_of eb
      have past : compare e 6144 = .gt := Int.compare_eq_gt.mpr large
      obtain ⟨s, rfl, -⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have keys_coef := decimal_keys_coef s c e
      have keys_exp := decimal_keys_exp s c e
      simp only [decimalTerm] at keys_coef keys_exp
      simp [«round_decimal_refuses_large_exponents:ensures/6», «decimal/3», «exponent_error?/1»,
        Rounding.«round_decimal/4», keys_coef, keys_exp, Erlang.erlang.«>/2», past]
      done
      """
  end
end
