defmodule Money.RoundingLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # Laws for `Money.Rounding.round_decimal/4`, the integer core of
  # `Money.round/2`: R1 (totality), R2 (the shape of the result), R3 (the
  # chosen neighbour), R4 (idempotence) and R5 (monotonicity) of
  # plans/formal-verification.md. The lemmas they use are in
  # `rounding_lemmas/RoundingLemmas.lean`.

  alias Money.Rounding

  # The per-mode case analyses of R3 to R5 take about 35 seconds uncached here,
  # more on a CI runner, past ExUnit's default of 60 seconds.
  @moduletag timeout: 600_000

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

  # The amount over the rounding unit (the increment times 10^-digits),
  # as an exact fraction, with `shift` the exponent plus the digits.
  def exact_fraction(coef, shift, increment) when shift >= 0 do
    {coef * Integer.pow(10, shift), increment}
  end

  def exact_fraction(coef, shift, increment) do
    {coef, increment * Integer.pow(10, -shift)}
  end

  # R3: the result is a whole number of units, and that number is the
  # amount itself when it is a whole number of units, and otherwise the
  # lower or the upper neighbour of the amount, as the mode chooses.
  def neighbour?({:ok, %Decimal{coef: coef}}, sign, amount_coef, shift, increment, mode)
      when is_integer(coef) do
    {numerator, denominator} = exact_fraction(amount_coef, shift, increment)
    multiples = div(coef, increment)

    rem(coef, increment) == 0 and chosen?(mode, sign, multiples, numerator, denominator)
  end

  def neighbour?(_result, _sign, _amount_coef, _shift, _increment, _mode) do
    false
  end

  # `multiples` units against the amount, `numerator / denominator` units
  # in magnitude.
  def chosen?(mode, sign, multiples, numerator, denominator) do
    scaled = multiples * denominator

    cond do
      scaled == numerator ->
        true

      scaled < numerator and numerator < scaled + denominator ->
        rounds_down?(mode, sign, 2 * (numerator - scaled), denominator, multiples)

      scaled - denominator < numerator and numerator < scaled ->
        rounds_up?(mode, sign, 2 * (scaled - numerator), denominator, multiples)

      true ->
        false
    end
  end

  # Whether the mode keeps the lower neighbour, `twice` being twice the
  # amount's distance above it in units of `1 / denominator`.
  def rounds_down?(:down, _sign, _twice, _denominator, _multiples) do
    true
  end

  def rounds_down?(:up, _sign, _twice, _denominator, _multiples) do
    false
  end

  def rounds_down?(:ceiling, sign, _twice, _denominator, _multiples) do
    sign == -1
  end

  def rounds_down?(:floor, sign, _twice, _denominator, _multiples) do
    sign == 1
  end

  def rounds_down?(mode, _sign, twice, denominator, multiples) do
    twice < denominator or (twice == denominator and down_on_tie?(mode, multiples))
  end

  # Whether the mode takes the upper neighbour, `twice` being twice the
  # amount's distance below it.
  def rounds_up?(:down, _sign, _twice, _denominator, _multiples) do
    false
  end

  def rounds_up?(:up, _sign, _twice, _denominator, _multiples) do
    true
  end

  def rounds_up?(:ceiling, sign, _twice, _denominator, _multiples) do
    sign == 1
  end

  def rounds_up?(:floor, sign, _twice, _denominator, _multiples) do
    sign == -1
  end

  def rounds_up?(mode, _sign, twice, denominator, multiples) do
    twice < denominator or (twice == denominator and up_on_tie?(mode, multiples))
  end

  # On a tie, `:half_up` takes the upper neighbour, `:half_down` the lower
  # and `:half_even` the even one; `multiples` is the neighbour taken.
  def down_on_tie?(:half_down, _multiples) do
    true
  end

  def down_on_tie?(:half_up, _multiples) do
    false
  end

  def down_on_tie?(:half_even, multiples) do
    rem(multiples, 2) == 0
  end

  def up_on_tie?(:half_up, _multiples) do
    true
  end

  def up_on_tie?(:half_down, _multiples) do
    false
  end

  def up_on_tie?(:half_even, multiples) do
    rem(multiples, 2) == 0
  end

  # R4: rounding a rounded amount again, with the same digits, increment
  # and mode, returns it unchanged.
  def rounds_to_itself?({:ok, rounded}, digits, increment, mode) do
    Rounding.round_decimal(rounded, digits, increment, mode) == {:ok, rounded}
  end

  def rounds_to_itself?(_result, _digits, _increment, _mode) do
    false
  end

  # R5: the first amount is at most the second, compared as integers at
  # the lower of the two exponents.
  def at_most?(sign1, coef1, exp1, sign2, coef2, exp2) when exp1 <= exp2 do
    sign1 * coef1 <= sign2 * coef2 * Integer.pow(10, exp2 - exp1)
  end

  def at_most?(sign1, coef1, exp1, sign2, coef2, exp2) do
    sign1 * coef1 * Integer.pow(10, exp1 - exp2) <= sign2 * coef2
  end

  # Both results are decimals at one exponent and the first is at most
  # the second.
  def not_above?(
        {:ok, %Decimal{sign: sign1, coef: coef1, exp: exp1}},
        {:ok, %Decimal{sign: sign2, coef: coef2, exp: exp2}}
      ) do
    exp1 == exp2 and sign1 * coef1 <= sign2 * coef2
  end

  def not_above?(_first, _second) do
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

    law round_decimal_chooses_neighbour(sign, coef, exp, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp <= 6144 and
          is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0 and
          mode?(mode),
      ensures:
        neighbour?(
          Rounding.round_decimal(decimal(sign, coef, exp), digits, increment, mode),
          sign,
          coef,
          exp + digits,
          increment,
          mode
        ),
      proof: ~LEAN"""
      simp only [«round_decimal_chooses_neighbour:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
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
      have nonzero : i ≠ 0 := by omega
      have coef_nonneg := rounded_nonneg m s c e d i nonneg positive
      have multiple := rounded_multiple m s c e d i
      have divided : roundedCoef m s c e d i / i =
          (exact c (e + d) i).1 / (exact c (e + d) i).2 +
            away m s ((exact c (e + d) i).1 / (exact c (e + d) i).2)
              (2 * ((exact c (e + d) i).1 % (exact c (e + d) i).2)) (exact c (e + d) i).2 := by
        rw [rounded_exact m s c e d i nonneg positive]
        exact Int.mul_ediv_cancel _ nonzero
      obtain ⟨numerator, denominator⟩ := exact_bounds c (e + d) i nonneg positive
      have split : (exact c (e + d) i).1 / (exact c (e + d) i).2 * (exact c (e + d) i).2 +
          (exact c (e + d) i).1 % (exact c (e + d) i).2 = (exact c (e + d) i).1 := by
        rw [Int.mul_comm]
        exact Int.mul_ediv_add_emod _ _
      have choose := chosen_eval m named s sign_one
        ((exact c (e + d) i).1 / (exact c (e + d) i).2) ((exact c (e + d) i).1 % (exact c (e + d) i).2)
        (exact c (e + d) i).2 (Int.ediv_nonneg numerator (Int.le_of_lt denominator))
        (Int.emod_nonneg _ (by omega)) (Int.emod_lt_of_pos _ denominator)
      rw [split] at choose
      have div_eval := Erlang.erlang.«div/2_nonneg» _ i coef_nonneg nonzero
      have rem_eval := Erlang.erlang.«rem/2_nonneg» _ i coef_nonneg nonzero
      rw [divided] at div_eval
      rw [multiple] at rem_eval
      simp [«round_decimal_chooses_neighbour:ensures/6», «decimal/3», «neighbour?/6», rounded,
        Lynx.Term.getMapKeys, exact_fraction_eval, div_eval, rem_eval, choose]
      done
      """

    law round_decimal_idempotent(sign, coef, exp, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp <= 6144 and
          is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0 and
          mode?(mode),
      ensures:
        rounds_to_itself?(
          Rounding.round_decimal(decimal(sign, coef, exp), digits, increment, mode),
          digits,
          increment,
          mode
        ),
      proof: ~LEAN"""
      simp only [«round_decimal_idempotent:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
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
      have whole : i * (roundedCoef m s c e d i / i) = roundedCoef m s c e d i := by
        have := Int.mul_ediv_add_emod (roundedCoef m s c e d i) i
        rw [rounded_multiple m s c e d i] at this
        omega
      have units : 0 ≤ roundedCoef m s c e d i / i :=
        Int.ediv_nonneg (rounded_nonneg m s c e d i nonneg positive) (Int.le_of_lt positive)
      have again := round_decimal_eval m named s (i * (roundedCoef m s c e d i / i)) (-d) d i
        sign_one (Int.mul_nonneg (Int.le_of_lt positive) units) (by omega) digits positive
      rw [rounded_of_multiple m s _ d i units positive, whole] at again
      simp only [decimalTerm] at rounded again
      simp [«round_decimal_idempotent:ensures/6», «decimal/3», «rounds_to_itself?/4», rounded,
        again]
      """

    law round_decimal_monotone(sign1, coef1, exp1, sign2, coef2, exp2, digits, increment, mode),
      requires:
        sign1 in [1, -1] and is_integer(coef1) and coef1 >= 0 and is_integer(exp1) and
          exp1 <= 6144 and sign2 in [1, -1] and is_integer(coef2) and coef2 >= 0 and
          is_integer(exp2) and exp2 <= 6144 and is_integer(digits) and digits >= 0 and
          is_integer(increment) and increment > 0 and mode?(mode) and
          at_most?(sign1, coef1, exp1, sign2, coef2, exp2),
      ensures:
        not_above?(
          Rounding.round_decimal(decimal(sign1, coef1, exp1), digits, increment, mode),
          Rounding.round_decimal(decimal(sign2, coef2, exp2), digits, increment, mode)
        ),
      proof: ~LEAN"""
      simp only [«round_decimal_monotone:requires/9», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨signed1, ci1⟩, cn1⟩, ei1⟩, eb1⟩, signed2⟩, ci2⟩, cn2⟩, ei2⟩, eb2⟩,
        di⟩, dn⟩, ii⟩, ip⟩, moded⟩, ordered⟩ := requires
      obtain ⟨c1, rfl⟩ := integer_of ci1
      obtain ⟨e1, rfl⟩ := integer_of ei1
      obtain ⟨c2, rfl⟩ := integer_of ci2
      obtain ⟨e2, rfl⟩ := integer_of ei2
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨m, rfl, named⟩ := mode_of moded
      have digits := ge_of dn
      have positive := gt_of ip
      obtain ⟨s1, rfl, sign1⟩ : ∃ s : Int, sign1 = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed1 with h | h <;> exact ⟨_, h, by simp⟩
      obtain ⟨s2, rfl, sign2⟩ : ∃ s : Int, sign2 = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed2 with h | h <;> exact ⟨_, h, by simp⟩
      have rounded1 :=
        round_decimal_eval m named s1 c1 e1 d i sign1 (ge_of cn1) (le_of eb1) digits positive
      have rounded2 :=
        round_decimal_eval m named s2 c2 e2 d i sign2 (ge_of cn2) (le_of eb2) digits positive
      simp only [decimalTerm] at rounded1 rounded2
      have monotone := rounded_monotone m named s1 s2 c1 c2 e1 e2 d i sign1 sign2 (ge_of cn1)
        (ge_of cn2) positive (at_most_eval ordered)
      simp [«round_decimal_monotone:ensures/9», «decimal/3», «not_above?/2», rounded1, rounded2,
        Lynx.Term.getMapKeys, monotone]
      """
  end
end
