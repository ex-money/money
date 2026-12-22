defmodule Money.RoundingLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # Laws for `Money.Rounding.round_decimal/4`, the integer core of
  # `Money.round/2`: R1 (totality), R2 (the shape of the result), R3 (the
  # chosen neighbour), R4 (idempotence) and R5 (monotonicity) of
  # plans/formal-verification.md; for `split_decimal/4`, the core of
  # `Money.split/3`: S1 to S4; for `spread_decimal/5`, the core of
  # `Money.spread/3`: S5; and for `integer_exp_decimal/4`, the core of
  # `Money.to_integer_exp/2`: E1 and E2; for `put_fraction_decimal/3`, the
  # core of `Money.put_fraction/2`: P1; for `Money.Arithmetic.add/2`,
  # `sub/2` and `mult/2`: A1; for `add_money/2` and `sub_money/2`: A2; for
  # `compare_money/2`: C1 and C2; for `sum_money/1`: M1 and M2; for
  # `negate_money/1` and `abs_money/1`: N1 to N4; for `convert/3` and
  # `cross_rate/2`: X1 and X2; for `Money.Arithmetic.div/2`: A3; and for
  # `Money.Proration.credit/6` and `credit_days/6`, the core of
  # `Money.Subscription`'s credits: Z1 to Z5. The lemmas they use are in
  # `rounding_lemmas/`: `RoundingLemmas.lean`, `SplittingLemmas.lean`,
  # `SpreadingLemmas.lean`, `IntegerLemmas.lean`, `FractionLemmas.lean`,
  # `DivisionLemmas.lean`, `SumLemmas.lean` and `ProrationLemmas.lean`.

  alias Money.Arithmetic
  alias Money.Proration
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

  def invalid_error?({:error, :invalid_arguments}) do
    true
  end

  def invalid_error?(_result) do
    false
  end

  # R1 over options: usable rounding terms, or an error that names its
  # reason.
  def terms_or_reason?({:ok, {digits, increment, mode}}) do
    is_integer(digits) and digits >= 0 and digits <= 6143 and is_integer(increment) and
      increment > 0 and mode?(mode)
  end

  def terms_or_reason?({:error, {reason, _value}}) when is_atom(reason) do
    true
  end

  def terms_or_reason?(_result) do
    false
  end

  # A2: a money of any currency, amount and format options.
  def money(currency, amount, format_options) do
    %Money{currency: currency, amount: amount, format_options: format_options}
  end

  # N1: the sign a negated amount has, positive for a zero.
  def negated_sign(sign, coef) do
    if coef == 0 do
      1
    else
      -sign
    end
  end

  # N2: a money negated twice.
  def negated_twice(money) do
    case Arithmetic.negate_money(money) do
      {:ok, negated} -> Arithmetic.negate_money(negated)
      error -> error
    end
  end

  # R1 over options: a valid `:currency_digits` choice.
  def choice?(choice) do
    choice in [:iso, :accounting, :cash, nil] or
      (is_integer(choice) and choice >= 0 and choice <= 6143)
  end

  # R1 over options: rounding terms, not an error.
  def succeeded?({:ok, {_digits, _increment, _mode}}) do
    true
  end

  def succeeded?(_result) do
    false
  end

  # R1: a finite decimal, as `round_decimal/4` reads one.
  def finite?(%Decimal{sign: sign, coef: coef, exp: exp}) do
    sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp)
  end

  def finite?(_amount) do
    false
  end

  # R1: the amount unchanged, or an error.
  def kept_or_refused?({:ok, result}, amount) do
    result == amount
  end

  def kept_or_refused?({:error, reason}, _amount) when is_atom(reason) do
    true
  end

  def kept_or_refused?(_result, _amount) do
    false
  end

  # A decimal's value as an integer number of `10 ^ lowest`, for an
  # exponent at least `lowest`.
  def value_at(sign, coef, exp, lowest) do
    sign * coef * Integer.pow(10, exp - lowest)
  end

  # S1: `parts` shares and the remainder add up to the amount exactly,
  # compared as integers at the lowest of the three exponents.
  def conserved?(
        {:ok,
         {%Decimal{sign: share_sign, coef: share_coef, exp: share_exp},
          %Decimal{sign: remainder_sign, coef: remainder_coef, exp: remainder_exp}}},
        sign,
        coef,
        exp,
        parts
      )
      when is_integer(share_coef) and is_integer(remainder_coef) do
    lowest = Kernel.min(exp, Kernel.min(share_exp, remainder_exp))

    value_at(sign, coef, exp, lowest) ==
      parts * value_at(share_sign, share_coef, share_exp, lowest) +
        value_at(remainder_sign, remainder_coef, remainder_exp, lowest)
  end

  def conserved?(_result, _sign, _coef, _exp, _parts) do
    false
  end

  # S2: the share is rounded as `shaped?/4` says, and the remainder is a
  # finite decimal.
  def split_shaped?({:ok, {share, %Decimal{coef: remainder_coef}}}, sign, digits, increment)
      when is_integer(remainder_coef) do
    shaped?({:ok, share}, sign, digits, increment)
  end

  def split_shaped?(_result, _sign, _digits, _increment) do
    false
  end

  # S3: the remainder is zero or has the amount's sign, and is less than
  # one rounding unit (the increment at `digits` fraction digits) for each
  # part, compared at the lower of its exponent and the unit's.
  def bounded?(
        {:ok, {_share, %Decimal{sign: remainder_sign, coef: remainder_coef, exp: remainder_exp}}},
        sign,
        parts,
        digits,
        increment
      )
      when is_integer(remainder_coef) do
    lowest = Kernel.min(remainder_exp, -digits)

    (remainder_coef == 0 or remainder_sign == sign) and
      value_at(1, remainder_coef, remainder_exp, lowest) <
        parts * value_at(1, increment, -digits, lowest)
  end

  def bounded?(_result, _sign, _parts, _digits, _increment) do
    false
  end

  # S5: a list of finite decimals whose exponents are -6176 to 6144.
  def portions?([%Decimal{sign: sign, coef: coef, exp: exp} | rest])
      when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
             exp >= -6176 and exp <= 6144 do
    portions?(rest)
  end

  def portions?([]) do
    true
  end

  def portions?(_portions) do
    false
  end

  # The exact sum of the portions in units of `10 ^ -6176`.
  def portion_sum([%Decimal{sign: sign, coef: coef, exp: exp} | rest]) do
    value_at(sign, coef, exp, -6176) + portion_sum(rest)
  end

  def portion_sum(_portions) do
    0
  end

  # S5: one share for each portion, each rounded as `shaped?/4` says with
  # its own sign, adding up exactly to the rounded amount.
  def spread?({:ok, shares}, {:ok, %Decimal{sign: sign, coef: coef}}, portions, digits, increment)
      when is_integer(coef) do
    same_length?(shares, portions) and shares_shaped?(shares, digits, increment) and
      share_sum(shares) == sign * coef
  end

  def spread?(_result, _rounded, _portions, _digits, _increment) do
    false
  end

  def same_length?([_ | rest], [_ | others]) do
    same_length?(rest, others)
  end

  def same_length?([], []) do
    true
  end

  def same_length?(_list, _other) do
    false
  end

  def shares_shaped?([%Decimal{sign: sign, coef: coef, exp: exp} | rest], digits, increment)
      when sign in [1, -1] and is_integer(coef) do
    coef >= 0 and rem(coef, increment) == 0 and exp == -digits and
      shares_shaped?(rest, digits, increment)
  end

  def shares_shaped?([], _digits, _increment) do
    true
  end

  def shares_shaped?(_shares, _digits, _increment) do
    false
  end

  def share_sum([%Decimal{sign: sign, coef: coef} | rest]) do
    sign * coef + share_sum(rest)
  end

  def share_sum(_shares) do
    0
  end

  # S5: the first list followed by the second.
  def concat([head | rest], tail) do
    [head | concat(rest, tail)]
  end

  def concat(_list, tail) do
    tail
  end

  def zero_error?({:error, :zero_portions}) do
    true
  end

  def zero_error?(_result) do
    false
  end

  # E1: the integer, in units of 10^-digits, and the remainder add up to
  # the amount exactly, compared at the smaller of its exponent and -digits.
  def reconstructs?(
        {:ok, {integer, %Decimal{sign: remainder_sign, coef: remainder_coef, exp: remainder_exp}}},
        sign,
        coef,
        exp,
        digits
      )
      when is_integer(integer) and is_integer(remainder_coef) and is_integer(remainder_exp) do
    lowest = min(exp, -digits)

    remainder_exp >= lowest and
      integer * Integer.pow(10, -digits - lowest) +
        value_at(remainder_sign, remainder_coef, remainder_exp, lowest) ==
        value_at(sign, coef, exp, lowest)
  end

  def reconstructs?(_result, _sign, _coef, _exp, _digits) do
    false
  end

  # E2: the decimal `Money.from_integer/3` builds from an integer.
  def integer_decimal(integer, digits) when integer < 0 do
    decimal(-1, -integer, -digits)
  end

  def integer_decimal(integer, digits) do
    decimal(1, integer, -digits)
  end

  # E2: the integer comes back with a zero remainder.
  def round_trips?({:ok, {integer, %Decimal{coef: 0}}}, integer) do
    true
  end

  def round_trips?(_result, _integer) do
    false
  end

  # P1: the result keeps the amount's sign and has exponent -digits; its
  # remainder by 10^digits is the fraction, and its quotient is the
  # amount's integer part: the largest whole number no greater than the
  # amount's magnitude, compared at the smaller of its exponent and 0.
  def fraction_put?(
        {:ok, %Decimal{sign: sign, coef: kept, exp: kept_exp}},
        sign,
        coef,
        exp,
        digits,
        fraction
      )
      when is_integer(kept) and is_integer(kept_exp) do
    scale = Integer.pow(10, digits)
    whole = div(kept, scale)
    lowest = min(exp, 0)

    kept_exp == -digits and rem(kept, scale) == fraction and
      value_at(1, whole, 0, lowest) <= value_at(1, coef, exp, lowest) and
      value_at(1, coef, exp, lowest) < value_at(1, whole + 1, 0, lowest)
  end

  def fraction_put?(_result, _sign, _coef, _exp, _digits, _fraction) do
    false
  end

  # A1: the result of an addition or subtraction (`direction` 1 or -1) is a
  # finite decimal at the smaller exponent whose value is exact.
  def combines?(
        {:ok, %Decimal{sign: sign, coef: coef, exp: exp}},
        {left_sign, left_coef, left_exp},
        {right_sign, right_coef, right_exp},
        direction
      )
      when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) do
    lowest = min(left_exp, right_exp)

    exp == lowest and
      value_at(sign, coef, exp, lowest) ==
        value_at(left_sign, left_coef, left_exp, lowest) +
          direction * value_at(right_sign, right_coef, right_exp, lowest)
  end

  def combines?(_result, _left, _right, _direction) do
    false
  end

  # A1: the result of a multiplication is a finite decimal at the sum of
  # the exponents whose value is exact.
  def multiplies?(
        {:ok, %Decimal{sign: sign, coef: coef, exp: exp}},
        {left_sign, left_coef, left_exp},
        {right_sign, right_coef, right_exp}
      )
      when sign in [1, -1] and is_integer(coef) and coef >= 0 do
    exp == left_exp + right_exp and
      sign * coef == left_sign * left_coef * (right_sign * right_coef)
  end

  def multiplies?(_result, _left, _right) do
    false
  end

  # A3: a quotient has at most 34 digits and the sign of the product of the
  # signs, and is within half a unit in its last place of the exact
  # quotient: twice |quotient × divisor − dividend| is at most one unit of
  # the quotient times the divisor, compared as integers at the smaller
  # exponent. A quotient whose exponent is out of range is an error.
  def divides?(
        {:ok, %Decimal{sign: sign, coef: coef, exp: exp}},
        {left_sign, left_coef, left_exp},
        {right_sign, right_coef, right_exp}
      )
      when is_integer(coef) and coef >= 0 and is_integer(exp) do
    lowest = min(exp + right_exp, left_exp)

    error =
      value_at(1, coef * right_coef, exp + right_exp, lowest) -
        value_at(1, left_coef, left_exp, lowest)

    sign == left_sign * right_sign and coef < Integer.pow(10, 34) and
      2 * abs(error) <= value_at(1, right_coef, exp + right_exp, lowest)
  end

  def divides?({:error, :exponent_out_of_range}, _left, _right) do
    true
  end

  def divides?(_result, _left, _right) do
    false
  end

  # A1: a finite decimal with an exponent from -6176 to 6144.
  def operand?({sign, coef, exp}) do
    sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp >= -6176 and
      exp <= 6144
  end

  def operand?(_operand) do
    false
  end

  def operand_decimal({sign, coef, exp}) do
    decimal(sign, coef, exp)
  end

  # X1: the exact product of two operands.
  def product({left_sign, left_coef, left_exp}, {right_sign, right_coef, right_exp}) do
    {left_sign * right_sign, left_coef * right_coef, left_exp + right_exp}
  end

  # X1 and X2: an exchange rate, a positive finite decimal.
  def positive_rate?(%Decimal{sign: 1, coef: coef, exp: exp})
      when is_integer(coef) and coef > 0 and is_integer(exp) do
    true
  end

  def positive_rate?(_rate) do
    false
  end

  # C2: the order of two operands' exact values, compared as integers at
  # the smaller exponent.
  def exact_order({left_sign, left_coef, left_exp}, {right_sign, right_coef, right_exp}) do
    lowest = min(left_exp, right_exp)

    integer_order(
      value_at(left_sign, left_coef, left_exp, lowest),
      value_at(right_sign, right_coef, right_exp, lowest)
    )
  end

  def integer_order(left, right) when left < right do
    :lt
  end

  def integer_order(left, right) when left > right do
    :gt
  end

  def integer_order(_left, _right) do
    :eq
  end

  # M1 and M2: a list of entries, each a finite amount with an exponent in
  # range, as `operand?/1` accepts, and format options.
  def entries?([{sign, coef, exp, _options} | rest]) do
    operand?({sign, coef, exp}) and entries?(rest)
  end

  def entries?([]) do
    true
  end

  def entries?(_entries) do
    false
  end

  # M1 and M2: the monies of one currency the entries describe.
  def monies(currency, [{sign, coef, exp, options} | rest]) do
    [money(currency, decimal(sign, coef, exp), options) | monies(currency, rest)]
  end

  def monies(_currency, _entries) do
    []
  end

  # M1: the lowest exponent of the entries and `lowest`.
  def entries_lowest([{_sign, _coef, exp, _options} | rest], lowest) do
    entries_lowest(rest, min(exp, lowest))
  end

  def entries_lowest(_entries, lowest) do
    lowest
  end

  # M1: the exact sum of the entries, as an integer number of `10 ^ lowest`.
  def entries_sum([{sign, coef, exp, _options} | rest], lowest) do
    value_at(sign, coef, exp, lowest) + entries_sum(rest, lowest)
  end

  def entries_sum(_entries, _lowest) do
    0
  end

  # M1: the format options of the last entry, or `options` for none.
  def last_options([{_sign, _coef, _exp, options} | rest], _options) do
    last_options(rest, options)
  end

  def last_options(_entries, options) do
    options
  end

  # M1: a money of the currency at the entries' lowest exponent whose value
  # is their exact sum, with the last entry's format options.
  def summed?(
        {:ok,
         %Money{
           currency: summed_currency,
           amount: %Decimal{sign: sign, coef: coef, exp: exp},
           format_options: options
         }},
        currency,
        [{_sign, _coef, first_exp, first_options} | _rest] = entries
      )
      when is_integer(coef) do
    lowest = entries_lowest(entries, first_exp)

    summed_currency === currency and exp == lowest and sign in [1, -1] and
      sign * coef == entries_sum(entries, lowest) and
      options === last_options(entries, first_options)
  end

  def summed?(_result, _currency, _entries) do
    false
  end

  # Z1: the result has exactly `digits` fraction digits and the sign of the
  # exact credit, whose value is `value * 10^exp / plan_days`, and is the
  # whole number of units that the mode chooses for it.
  def prorated?(
        {:ok, %Decimal{sign: sign, coef: coef, exp: rounded_exp}},
        {value, exp, plan_days},
        digits,
        increment,
        mode
      )
      when is_integer(coef) and coef >= 0 do
    {numerator, denominator} = exact_fraction(abs(value), exp + digits, increment)

    rounded_exp == -digits and sign == value_sign(value) and rem(coef, increment) == 0 and
      chosen?(mode, sign, div(coef, increment), numerator, denominator * plan_days)
  end

  def prorated?(_result, _exact, _digits, _increment, _mode) do
    false
  end

  def value_sign(value) when value < 0 do
    -1
  end

  def value_sign(_value) do
    1
  end

  # Z2: a credit that is not negative and at most the rounded price, both
  # at one exponent.
  def within_price?(
        {:ok, %Decimal{sign: 1, coef: credit, exp: exp}},
        {:ok, %Decimal{sign: 1, coef: price, exp: price_exp}}
      )
      when is_integer(credit) do
    exp == price_exp and credit >= 0 and credit <= price
  end

  def within_price?(_credit, _price) do
    false
  end

  # Z3 and Z5: a whole number of days that is the one the mode chooses for
  # `value / cost`, with the quotient's sign.
  def funds?({:ok, days}, value, cost, mode) when is_integer(days) do
    sign = value_sign(value * cost)

    days == sign * abs(days) and chosen?(mode, sign, abs(days), abs(value), abs(cost))
  end

  def funds?(_result, _value, _cost, _mode) do
    false
  end

  # Z5: the lower of two operands' exponents, and an operand's value as an
  # integer number of `10 ^ lowest`.
  def operand_lowest({_left_sign, _left_coef, left_exp}, {_sign, _coef, exp}) do
    min(left_exp, exp)
  end

  def operand_value({sign, coef, exp}, lowest) do
    value_at(sign, coef, exp, lowest)
  end

  # Z4: the days of a free plan that a value buys: none for no value, and
  # an error for any other.
  def free_plan_days(0) do
    {:ok, 0}
  end

  def free_plan_days(_value) do
    {:error, :zero_price}
  end

  # Z4: a finite price with an exponent in range.
  def price?(%Decimal{sign: sign, coef: coef, exp: exp}) do
    operand?({sign, coef, exp})
  end

  def price?(_price) do
    false
  end

  laws "rounding" do
    postlude ["rounding_lemmas"]
    termination_suffix &Rounding.strip_zeros/4, ~LEAN"partial_fixpoint"

    cutoff &Kernel.inspect/1
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Arithmetic.trailing_zeros/2, ~LEAN"partial_fixpoint"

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

    # R1, for invalid arguments: a finite amount in range with digits, an
    # increment or a mode outside their ranges, whatever terms they are,
    # returns `{:error, :invalid_arguments}` rather than raising.
    law round_decimal_refuses_invalid_arguments(sign, coef, exp, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp <= 6144 and
          not (is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0 and
                 mode?(mode)),
      ensures:
        invalid_error?(Rounding.round_decimal(decimal(sign, coef, exp), digits, increment, mode)),
      proof: ~LEAN"""
      simp only [«round_decimal_refuses_invalid_arguments:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, eb⟩, invalid⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      have nonneg := ge_of cn
      have bounded := le_of eb
      have inside : compare e 6144 ≠ .gt := by
        rw [ne_eq, Int.compare_eq_gt]
        omega
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have keys_coef := decimal_keys_coef s c e
      have keys_exp := decimal_keys_exp s c e
      have keys := decimal_keys_all s c e
      simp only [decimalTerm] at keys_coef keys_exp keys
      have strict : Erlang.erlang.«=:=/2» (.atom "false") (.atom "true") = .ok (.atom "false") :=
        by rfl
      rcases sign_one with rfl | rfl <;>
        simp [«round_decimal_refuses_invalid_arguments:ensures/6», «decimal/3», «invalid_error?/1»,
          Rounding.«round_decimal/4», keys_coef, keys_exp, keys, Erlang.erlang.«>/2», inside,
          nonneg] <;>
        (by_cases hd : ∃ d : Int, digits = .integer d ∧ 0 ≤ d
         · obtain ⟨d, rfl, dn⟩ := hd
           by_cases hi : ∃ i : Int, increment = .integer i ∧ 0 < i
           · obtain ⟨i, rfl, ip⟩ := hi
             have mode_invalid := invalid
             simp [dn, ip] at mode_invalid
             have above : compare i 0 = .gt := Int.compare_eq_gt.mpr ip
             cases mode <;> simp [«mode?/1», strict, dn, above] at mode_invalid ⊢
             rename_i m
             by_cases known : m = "down" ∨ m = "half_up" ∨ m = "half_even" ∨ m = "ceiling" ∨
                 m = "floor" ∨ m = "half_down" ∨ m = "up"
             · rcases known with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
                 simp [Erlang.erlang.«not/1»] at mode_invalid
             · simp only [not_or] at known
               obtain ⟨k1, k2, k3, k4, k5, k6, k7⟩ := known
               simp [k1, k2, k3, k4, k5, k6, k7, strict]
           · cases increment <;> simp [strict, dn] at hi ⊢
             rename_i i
             have negative : compare i 0 ≠ .gt := by
               rw [ne_eq, Int.compare_eq_gt]
               omega
             simp [negative, strict]
         · cases digits <;> simp [strict] at hd ⊢
           rename_i d
           have negative : ¬ 0 ≤ d := by omega
           simp [negative, strict])
      """

    # R1, for an amount that is not a finite decimal: NaN comes back
    # unchanged, and anything else, an infinity, a malformed `Decimal` or any
    # other term, returns an error rather than raising, whatever the other
    # arguments.
    law round_decimal_refuses_invalid_amounts(amount, digits, increment, mode),
      requires: not finite?(amount),
      ensures: kept_or_refused?(Rounding.round_decimal(amount, digits, increment, mode), amount),
      proof: ~LEAN"""
      cases amount
      all_goals try (simp [«round_decimal_refuses_invalid_amounts:ensures/4», Rounding.«round_decimal/4»,
        «kept_or_refused?/2», Lynx.Term.getMapKeys]; done)
      rename_i entries
      simp [«round_decimal_refuses_invalid_amounts:requires/4», «finite?/1»,
        Lynx.Term.getMapKeys_map] at requires
      simp [«round_decimal_refuses_invalid_amounts:ensures/4», Rounding.«round_decimal/4»,
        «kept_or_refused?/2», Lynx.Term.getMapKeys_map]
      generalize Lynx.Term.mapLookup entries (.atom "__struct__") = S at requires ⊢
      generalize Lynx.Term.mapLookup entries (.atom "coef") = C at requires ⊢
      generalize Lynx.Term.mapLookup entries (.atom "exp") = E at requires ⊢
      generalize Lynx.Term.mapLookup entries (.atom "sign") = G at requires ⊢
      cases S <;> cases C <;> cases E <;> cases G <;> simp at requires ⊢
      case map.some.some.none.none =>
        rename_i v c
        by_cases hv : v = .atom "Elixir.Decimal"
        · subst hv
          cases c <;> try simp
          rename_i name
          by_cases nan : name = "NaN"
          · subst nan; simp
          by_cases inf : name = "inf"
          · subst inf; simp
          simp [nan, inf]
        · cases v <;> try simp
          rename_i name
          simp at hv
          simp [hv]
      case map.some.some.none.some =>
        rename_i v c g
        by_cases hv : v = .atom "Elixir.Decimal"
        · subst hv
          cases c <;> try simp
          rename_i name
          by_cases nan : name = "NaN"
          · subst nan; simp
          by_cases inf : name = "inf"
          · subst inf; simp
          simp [nan, inf]
        · cases v <;> try simp
          rename_i name
          simp at hv
          simp [hv]
      case map.some.none.some.none =>
        rename_i v e
        by_cases hv : v = .atom "Elixir.Decimal"
        · subst hv
          cases e <;> try simp
          rename_i m
          by_cases big : 6144 < m <;> simp [big]
        · cases v <;> try simp
          rename_i name
          simp at hv
          simp [hv]
      case map.some.none.some.some =>
        rename_i v e g
        by_cases hv : v = .atom "Elixir.Decimal"
        · subst hv
          cases e <;> try simp
          rename_i m
          by_cases big : 6144 < m <;> simp [big]
        · cases v <;> try simp
          rename_i name
          simp at hv
          simp [hv]
      case map.some.some.some.none =>
        rename_i v c e
        by_cases hv : v = .atom "Elixir.Decimal"
        · subst hv
          by_cases nan : c = .atom "NaN"
          · subst nan; simp
          by_cases inf : c = .atom "inf"
          · subst inf; simp
          cases c <;> cases e <;> (try simp_all)
          all_goals (rename_i m; by_cases big : (6144 : Int) < m <;> simp_all)
        · cases v <;> try simp
          rename_i name
          simp at hv
          simp [hv]
      case map.some.some.some.some =>
        rename_i v c e g
        by_cases hv : v = .atom "Elixir.Decimal"
        · subst hv
          by_cases nan : c = .atom "NaN"
          · subst nan; simp
          by_cases inf : c = .atom "inf"
          · subst inf; simp
          have strict : Erlang.erlang.«=:=/2» (.atom "false") (.atom "true") = .ok (.atom "false") :=
            by rfl
          have int_cases : ∀ t : Lynx.Term, (∃ n, t = .integer n) ∨
              Erlang.erlang.«is_integer/1» t = .ok (.atom "false") := by
            intro t
            cases t <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false]
          split
          · rename_i heq; simp at heq; exact absurd heq nan
          split
          · rename_i heq; simp at heq; exact absurd heq inf
          by_cases hg : g = .integer 1 ∨ g = .integer (-1)
          · rcases int_cases e with ⟨m, rfl⟩ | enot <;> rcases int_cases c with ⟨n, rfl⟩ | cnot
            · by_cases big : (6144 : Int) < m
              · simp [big]
              by_cases cn : 0 ≤ n
              · rcases hg with rfl | rfl <;> simp [cn, Erlang.erlang.«not/1»] at requires
              · rcases hg with rfl | rfl <;> simp [big, cn, strict]
            · by_cases big : (6144 : Int) < m
              · simp [big]
              rcases hg with rfl | rfl <;> simp [big, cnot, strict]
            · by_cases cn : 0 ≤ n <;> rcases hg with rfl | rfl <;> simp [enot, cn, strict]
            · rcases hg with rfl | rfl <;> simp [enot, cnot, strict]
          · simp only [not_or] at hg
            obtain ⟨g1, g2⟩ := hg
            rcases int_cases e with ⟨m, rfl⟩ | enot
            · by_cases big : (6144 : Int) < m
              · simp [big]
              · simp [big, g1, g2, strict]
            · simp [enot, g1, g2, strict]
        · cases v <;> try simp
          rename_i name
          simp at hv
          simp [hv]
      """

    # R1 over options: whatever the currency and the options, the
    # rounding terms are usable ones or an error, never an exception.
    law rounding_terms_total(currency, options),
      ensures: terms_or_reason?(Rounding.rounding_terms(currency, options)),
      proof: ~LEAN"""
      obtain ⟨choice, chosen⟩ := option_ok options (.atom "currency_digits") (.atom "iso")
      obtain ⟨mode, moded⟩ := option_ok options (.atom "rounding_mode") (.atom "half_even")
      rcases currency_digits_out currency choice with ⟨n, low, high, digits⟩ | ⟨a, v, digits⟩
      · rcases currency_increment_out currency choice with ⟨i, positive, increment⟩ | ⟨a, v, increment⟩
        · by_cases known : mode = .atom "down" ∨ mode = .atom "half_up" ∨
              mode = .atom "half_even" ∨ mode = .atom "ceiling" ∨ mode = .atom "floor" ∨
              mode = .atom "half_down" ∨ mode = .atom "up"
          · rcases known with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
              simp [«rounding_terms_total:ensures/2», Rounding.«rounding_terms/2», chosen, moded,
                digits, increment, «terms_or_reason?/1», «mode?/1», low, high, positive]
          · simp only [not_or] at known
            obtain ⟨k1, k2, k3, k4, k5, k6, k7⟩ := known
            simp [«rounding_terms_total:ensures/2», Rounding.«rounding_terms/2», chosen, moded,
              digits, increment, «terms_or_reason?/1», k1, k2, k3, k4, k5, k6, k7]
        · simp [«rounding_terms_total:ensures/2», Rounding.«rounding_terms/2», chosen, digits,
            increment, «terms_or_reason?/1»]
      · simp [«rounding_terms_total:ensures/2», Rounding.«rounding_terms/2», chosen, digits,
          «terms_or_reason?/1»]
      """

    # R1 over options: a well-formed currency with a valid digits choice
    # and rounding mode always gives rounding terms.
    law rounding_terms_succeeds(currency, choice, mode),
      requires: Rounding.currency_shaped?(currency) and choice?(choice) and mode?(mode),
      ensures:
        succeeded?(Rounding.rounding_terms(currency, currency_digits: choice, rounding_mode: mode)),
      proof: ~LEAN"""
      simp only [«rounding_terms_succeeds:requires/3», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨shaped, chosen⟩, moded⟩ := requires
      obtain ⟨entries, rfl, struct, digits, cash, iso, rounding, cashRounding⟩ :=
        shaped_map currency shaped
      obtain ⟨n, hn⟩ := shaped_digits entries choice struct digits cash iso (choice_valid choice chosen)
      obtain ⟨i, positive, hi⟩ := shaped_increment entries choice struct rounding cashRounding
      have different : Erlang.erlang.«=:=/2» (.atom "rounding_mode") (.atom "currency_digits") =
          .ok (.atom "false") := by rfl
      rcases mode_valid mode moded with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
        simp [«rounding_terms_succeeds:ensures/3», Rounding.«rounding_terms/2», Rounding.«option/3»,
          hn, hi, different, «succeeded?/1»]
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

    # S1: conservation.
    law split_decimal_conserves(sign, coef, exp, parts, digits, increment),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
          exp >= -6176 and exp <= 6144 and is_integer(parts) and parts >= 1 and
          is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0,
      ensures:
        conserved?(
          Rounding.split_decimal(decimal(sign, coef, exp), parts, digits, increment),
          sign,
          coef,
          exp,
          parts
        ),
      proof: ~LEAN"""
      simp only [«split_decimal_conserves:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, ea⟩, eb⟩, pi⟩, pp⟩, di⟩, dn⟩, ii⟩, ip⟩ :=
        requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨p, rfl⟩ := integer_of pi
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have split := split_decimal_eval s c e d i p sign_one (ge_of cn) (ge_of ea) (le_of eb)
        (ge_of dn) (gt_of ip) (ge_of pp)
      have conserved := split_conserved s c e d i p sign_one (ge_of cn) (gt_of ip) (ge_of pp)
      simp [«split_decimal_conserves:ensures/6», decimal_eval, split, conserved]
      """

    # S2: the share is a non-negative multiple of the increment at
    # `digits` fraction digits, with the amount's sign.
    law split_decimal_shaped(sign, coef, exp, parts, digits, increment),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
          exp >= -6176 and exp <= 6144 and is_integer(parts) and parts >= 1 and
          is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0,
      ensures:
        split_shaped?(
          Rounding.split_decimal(decimal(sign, coef, exp), parts, digits, increment),
          sign,
          digits,
          increment
        ),
      proof: ~LEAN"""
      simp only [«split_decimal_shaped:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, ea⟩, eb⟩, pi⟩, pp⟩, di⟩, dn⟩, ii⟩, ip⟩ :=
        requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨p, rfl⟩ := integer_of pi
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have split := split_decimal_eval s c e d i p sign_one (ge_of cn) (ge_of ea) (le_of eb)
        (ge_of dn) (gt_of ip) (ge_of pp)
      obtain ⟨share, left⟩ := split_nonneg c e d i p (ge_of cn) (gt_of ip) (ge_of pp)
      have shaped := split_shaped s _ _ (min e (-d)) d i share left (gt_of ip)
      simp [«split_decimal_shaped:ensures/6», decimal_eval, split, shaped]
      """

    # S3: the remainder has the amount's sign and is less than `parts` units.
    law split_decimal_bounded(sign, coef, exp, parts, digits, increment),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
          exp >= -6176 and exp <= 6144 and is_integer(parts) and parts >= 1 and
          is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0,
      ensures:
        bounded?(
          Rounding.split_decimal(decimal(sign, coef, exp), parts, digits, increment),
          sign,
          parts,
          digits,
          increment
        ),
      proof: ~LEAN"""
      simp only [«split_decimal_bounded:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, ea⟩, eb⟩, pi⟩, pp⟩, di⟩, dn⟩, ii⟩, ip⟩ :=
        requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨p, rfl⟩ := integer_of pi
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have split := split_decimal_eval s c e d i p sign_one (ge_of cn) (ge_of ea) (le_of eb)
        (ge_of dn) (gt_of ip) (ge_of pp)
      have bounded := split_bounded s c e d i p (ge_of cn) (gt_of ip) (ge_of pp)
      simp [«split_decimal_bounded:ensures/6», decimal_eval, split, bounded]
      """

    # S4, with S1 to S3, which return `{:ok, {share, remainder}}` for every
    # finite amount and valid arguments: an exponent outside -6176 to 6144
    # returns an error.
    law split_decimal_refuses_exponents(sign, coef, exp, parts, digits, increment),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
          (exp < -6176 or exp > 6144),
      ensures:
        exponent_error?(Rounding.split_decimal(decimal(sign, coef, exp), parts, digits, increment)),
      proof: ~LEAN"""
      simp only [«split_decimal_refuses_exponents:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true, Lynx.Except.orElse_eq_true] at requires
      obtain ⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, outside⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨s, rfl, -⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have keys_coef := decimal_keys_coef s c e
      have keys_exp := decimal_keys_exp s c e
      by_cases small : e < -6176
      · simp [«split_decimal_refuses_exponents:ensures/6», decimal_eval, «exponent_error?/1»,
          Rounding.«split_decimal/4», keys_coef, keys_exp, small]
      · have large : 6144 < e := by
          simp [small] at outside
          omega
        simp [«split_decimal_refuses_exponents:ensures/6», decimal_eval, «exponent_error?/1»,
          Rounding.«split_decimal/4», Rounding.«round_quotient/5», keys_coef, keys_exp, small,
          large]
      """

    # S4: parts that are not a positive integer return an error.
    law split_decimal_refuses_parts(sign, coef, exp, parts, digits, increment),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
          exp >= -6176 and exp <= 6144 and not (is_integer(parts) and parts >= 1),
      ensures:
        invalid_error?(Rounding.split_decimal(decimal(sign, coef, exp), parts, digits, increment)),
      proof: ~LEAN"""
      simp only [«split_decimal_refuses_parts:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, ea⟩, eb⟩, invalid⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨s, rfl, -⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have keys_coef := decimal_keys_coef s c e
      have keys_exp := decimal_keys_exp s c e
      have small : ¬ e < -6176 := by have := ge_of ea; omega
      have large : ¬ 6144 < e := by have := le_of eb; omega
      by_cases whole : ∃ n, parts = .integer n
      · obtain ⟨n, rfl⟩ := whole
        have below : n < 1 := by simpa using invalid
        simp [«split_decimal_refuses_parts:ensures/6», decimal_eval, «invalid_error?/1»,
          Rounding.«split_decimal/4», Rounding.«round_quotient/5», keys_coef, keys_exp, small,
          large, below,
          Erlang.erlang.«not/1»]
      · have other : Erlang.erlang.«is_integer/1» parts = .ok (.atom "false") := by
          cases parts <;> simp_all [Erlang.erlang.«is_integer/1», Lynx.Term.false]
        simp [«split_decimal_refuses_parts:ensures/6», decimal_eval, «invalid_error?/1»,
          Rounding.«split_decimal/4», Rounding.«round_quotient/5», keys_coef, keys_exp, small,
          large, other,
          Erlang.erlang.«not/1»]
      """

    # S5: a finite amount spread across portions that do not sum to zero
    # gives one share for each portion, each a multiple of the increment at
    # `digits` fraction digits, adding up exactly to the rounded amount.
    law spread_decimal_spreads(sign, coef, exp, portions, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp <= 6144 and
          match?([_ | _], portions) and portions?(portions) and portion_sum(portions) != 0 and
          is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0 and
          mode?(mode),
      ensures:
        spread?(
          Rounding.spread_decimal(decimal(sign, coef, exp), portions, digits, increment, mode),
          Rounding.round_decimal(decimal(sign, coef, exp), digits, increment, mode),
          portions,
          digits,
          increment
        ),
      proof: ~LEAN"""
      simp only [«spread_decimal_spreads:requires/7», Lynx.Term.true] at requires
      rw [Lynx.Except.bind_eq_ok] at requires
      obtain ⟨first, conditions, rest⟩ := requires
      simp only [Lynx.Except.andAlso_eq_true] at rest
      obtain ⟨⟨⟨⟨⟨⟨chosen, summed⟩, di⟩, dn⟩, ii⟩, ip⟩, moded⟩ := rest
      split at chosen
      · simp at chosen
      · simp only [Lynx.Except.andAlso_eq_true] at conditions
        obtain ⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, eb⟩, consed⟩ := conditions
        obtain ⟨c, rfl⟩ := integer_of ci
        obtain ⟨e, rfl⟩ := integer_of ei
        obtain ⟨d, rfl⟩ := integer_of di
        obtain ⟨i, rfl⟩ := integer_of ii
        obtain ⟨m, rfl, named⟩ := mode_of moded
        obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
          rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
        obtain ⟨qs, rfl, valid⟩ := portions_of _ chosen
        cases qs with
        | nil => simp [portionTerms] at consed
        | cons q qs =>
          rw [portion_sum_eval _ valid] at summed
          have total : ((q :: qs).map (scaleOf (-6176))).sum ≠ 0 := by simpa using summed
          have spread := spread_decimal_eval m named s c e d i sign_one (ge_of cn) (le_of eb)
            (ge_of dn) (gt_of ip) q qs valid (spread_nonzero q qs valid total)
          have rounded := round_decimal_eval m named s c e d i sign_one (ge_of cn) (le_of eb)
            (ge_of dn) (gt_of ip)
          have holds := spread_holds m s c e d i (gt_of ip) q qs
          simp [«spread_decimal_spreads:ensures/7», decimal_eval, spread, rounded, holds]
      · simp at chosen
      """

    # S5: portions whose exact sum is zero return an error.
    law spread_decimal_refuses_zero_sums(sign, coef, exp, portions, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp <= 6144 and
          match?([_ | _], portions) and portions?(portions) and portion_sum(portions) == 0 and
          is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0 and
          mode?(mode),
      ensures:
        zero_error?(
          Rounding.spread_decimal(decimal(sign, coef, exp), portions, digits, increment, mode)
        ),
      proof: ~LEAN"""
      simp only [«spread_decimal_refuses_zero_sums:requires/7», Lynx.Term.true] at requires
      rw [Lynx.Except.bind_eq_ok] at requires
      obtain ⟨first, conditions, rest⟩ := requires
      simp only [Lynx.Except.andAlso_eq_true] at rest
      obtain ⟨⟨⟨⟨⟨⟨chosen, summed⟩, di⟩, dn⟩, ii⟩, ip⟩, moded⟩ := rest
      split at chosen
      · simp at chosen
      · simp only [Lynx.Except.andAlso_eq_true] at conditions
        obtain ⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, eb⟩, consed⟩ := conditions
        obtain ⟨c, rfl⟩ := integer_of ci
        obtain ⟨e, rfl⟩ := integer_of ei
        obtain ⟨d, rfl⟩ := integer_of di
        obtain ⟨i, rfl⟩ := integer_of ii
        obtain ⟨m, rfl, named⟩ := mode_of moded
        obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
          rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
        obtain ⟨qs, rfl, valid⟩ := portions_of _ chosen
        cases qs with
        | nil => simp [portionTerms] at consed
        | cons q qs =>
          rw [portion_sum_eval _ valid] at summed
          have total : ((q :: qs).map (scaleOf (-6176))).sum = 0 := by simpa using summed
          have spread := spread_decimal_zero_eval m named s c e d i sign_one (ge_of cn) (le_of eb)
            (ge_of dn) (gt_of ip) q qs valid (spread_zero q qs valid total)
          simp [«spread_decimal_refuses_zero_sums:ensures/7», decimal_eval, spread, «zero_error?/1»]
      · simp at chosen
      """

    # S5: no portions return an error.
    law spread_decimal_refuses_no_portions(sign, coef, exp, digits, increment, mode),
      requires: sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp),
      ensures:
        invalid_error?(
          Rounding.spread_decimal(decimal(sign, coef, exp), [], digits, increment, mode)
        ),
      proof: ~LEAN"""
      simp only [«spread_decimal_refuses_no_portions:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨signed, ci⟩, cn⟩, ei⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨s, rfl, -⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have keys_coef := decimal_keys_coef s c e
      simp [«spread_decimal_refuses_no_portions:ensures/6», decimal_eval, «invalid_error?/1»,
        Rounding.«spread_decimal/5», keys_coef]
      """

    # S5: a portion's exponent outside -6176 to 6144 returns an error, for
    # a finite amount and valid arguments: valid portions, then a finite
    # decimal with an exponent outside the range, then any portions.
    law spread_decimal_refuses_exponents(
          sign,
          coef,
          exp,
          before,
          portion_sign,
          portion_coef,
          portion_exp,
          rest,
          digits,
          increment,
          mode
        ),
        requires:
          sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and exp <= 6144 and
            portions?(before) and portion_sign in [1, -1] and is_integer(portion_coef) and
            portion_coef >= 0 and is_integer(portion_exp) and
            (portion_exp < -6176 or portion_exp > 6144) and is_integer(digits) and digits >= 0 and
            is_integer(increment) and increment > 0 and mode?(mode),
        ensures:
          exponent_error?(
            Rounding.spread_decimal(
              decimal(sign, coef, exp),
              concat(before, [decimal(portion_sign, portion_coef, portion_exp) | rest]),
              digits,
              increment,
              mode
            )
          ),
        proof: ~LEAN"""
        simp only [«spread_decimal_refuses_exponents:requires/11», Lynx.Term.true,
          Lynx.Except.andAlso_eq_true, Lynx.Except.orElse_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, eb⟩, chosen⟩, bad_signed⟩, bci⟩, bcn⟩, bei⟩,
          outside⟩, di⟩, dn⟩, ii⟩, ip⟩, moded⟩ := requires
        obtain ⟨c, rfl⟩ := integer_of ci
        obtain ⟨e, rfl⟩ := integer_of ei
        obtain ⟨bc, rfl⟩ := integer_of bci
        obtain ⟨be, rfl⟩ := integer_of bei
        obtain ⟨d, rfl⟩ := integer_of di
        obtain ⟨i, rfl⟩ := integer_of ii
        obtain ⟨m, rfl, named⟩ := mode_of moded
        obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
          rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
        obtain ⟨bs, rfl, bad_one⟩ : ∃ s : Int, portion_sign = .integer s ∧ (s = 1 ∨ s = -1) := by
          rcases sign_of bad_signed with h | h <;> exact ⟨_, h, by simp⟩
        have range : be < -6176 ∨ 6144 < be := by
          simp at outside
          omega
        obtain ⟨qs, rfl, valid⟩ := portions_of _ chosen
        have refused := spread_decimal_refuses m named s c e d i sign_one (ge_of cn) (le_of eb)
          (ge_of dn) (gt_of ip) bs bc be bad_one (ge_of bcn) range rest qs valid
        simp [«spread_decimal_refuses_exponents:ensures/11», decimal_eval, concat_eval, refused,
          «exponent_error?/1»]
        """

    # E1: `integer_exp_decimal/4`, the core of `Money.to_integer_exp/2`,
    # gives an integer and a remainder that add up to the amount exactly.
    law integer_exp_decimal_reconstructs(sign, coef, exp, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
          exp >= -6176 and exp <= 6144 and is_integer(digits) and digits >= 0 and
          digits <= 6176 and is_integer(increment) and increment > 0 and mode?(mode),
      ensures:
        reconstructs?(
          Rounding.integer_exp_decimal(decimal(sign, coef, exp), digits, increment, mode),
          sign,
          coef,
          exp,
          digits
        ),
      proof: ~LEAN"""
      simp only [«integer_exp_decimal_reconstructs:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, el⟩, eh⟩, di⟩, dn⟩, dw⟩, ii⟩, ip⟩, moded⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨m, rfl, named⟩ := mode_of moded
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have low := ge_of el
      have digits := ge_of dn
      have wide := le_of dw
      obtain ⟨r', e', t, result, signed_t, product, scaled, above⟩ :=
        integer_exp_eval m named s c e d i sign_one (ge_of cn) low (le_of eh) digits wide (gt_of ip)
      have unit := pow_ten (-d - min e (-d)) (by omega)
      have remainder := value_at_eval t
        (s * c * 10 ^ (e - min e e').toNat - s * r' * 10 ^ (e' - min e e').toNat).natAbs
        (min e e') (min e (-d)) (by omega)
      have amount := value_at_eval s c e (min e (-d)) (by omega)
      have keys := decimal_keys_all t
        (s * c * 10 ^ (e - min e e').toNat - s * r' * 10 ^ (e' - min e e').toNat).natAbs (min e e')
      have ordered : min e (-d) ≤ min e e' := by omega
      simp [«integer_exp_decimal_reconstructs:ensures/6», decimal_eval, result,
        «reconstructs?/5», keys, unit, remainder, amount, ordered]
      rw [product, scaled]
      exact reconstructed s c e r' e' d above
      """

    # E2: an integer that is a multiple of the increment, made into a
    # decimal as `Money.from_integer/3` makes it, comes back from
    # `integer_exp_decimal/4` unchanged, with a zero remainder.
    law integer_exp_decimal_round_trips(integer, digits, increment, mode),
      requires:
        is_integer(integer) and is_integer(digits) and digits >= 0 and digits <= 6176 and
          is_integer(increment) and increment > 0 and rem(integer, increment) == 0 and
          mode?(mode),
      ensures:
        round_trips?(
          Rounding.integer_exp_decimal(integer_decimal(integer, digits), digits, increment, mode),
          integer
        ),
      proof: ~LEAN"""
      simp only [«integer_exp_decimal_round_trips:requires/4», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨ni, di⟩, dn⟩, dw⟩, ii⟩, ip⟩, divides⟩, moded⟩ := requires
      obtain ⟨n, rfl⟩ := integer_of ni
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨m, rfl, named⟩ := mode_of moded
      have positive := gt_of ip
      obtain ⟨q, multiple⟩ := divides_of positive divides
      have magnitude : (n.natAbs : Int) = i * (q.natAbs : Int) := by
        rw [multiple, Int.natAbs_mul, Int.natCast_mul, Int.natAbs_of_nonneg (by omega)]
      have signed : (if n < 0 then (-1 : Int) else 1) = 1 ∨ (if n < 0 then (-1 : Int) else 1) = -1 := by
        split <;> simp
      obtain ⟨r', e', t, result, -, -, scaled, above⟩ :=
        integer_exp_eval m named (if n < 0 then -1 else 1) n.natAbs (-d) d i signed (by omega)
          (by have := le_of dw; omega) (by have := ge_of dn; omega) (ge_of dn) (le_of dw) positive
      have rounded := rounded_of_multiple m (if n < 0 then -1 else 1) q.natAbs d i (by omega) positive
      rw [← magnitude] at rounded
      rw [rounded] at result scaled
      have zero := remainder_zero (if n < 0 then -1 else 1) n.natAbs r' e' d scaled above
      have whole : (if n < 0 then (-1 : Int) else 1) * n.natAbs = n := by
        split <;> omega
      rw [zero, whole] at result
      simp [«integer_exp_decimal_round_trips:ensures/4», integer_decimal_eval, result,
        «round_trips?/2», decimal_keys_coef]
      """

    # P1: `put_fraction_decimal/3`, the core of `Money.put_fraction/2`,
    # keeps the amount's sign and integer part and sets its fraction.
    law put_fraction_decimal_keeps_whole(sign, coef, exp, digits, fraction),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
          exp >= -6176 and exp <= 6144 and is_integer(digits) and digits >= 0 and
          is_integer(fraction) and fraction >= 0 and fraction < Integer.pow(10, digits),
      ensures:
        fraction_put?(
          Rounding.put_fraction_decimal(decimal(sign, coef, exp), digits, fraction),
          sign,
          coef,
          exp,
          digits,
          fraction
        ),
      proof: ~LEAN"""
      simp only [«put_fraction_decimal_keeps_whole:requires/5», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, el⟩, eh⟩, di⟩, dn⟩, fi⟩, fn⟩, small⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨f, rfl⟩ := integer_of fi
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have digits := ge_of dn
      have positive := ge_of fn
      have power := pow_ten d digits
      have fits : f < 10 ^ d.toNat := by
        simpa [power] using small
      have nonneg := ge_of cn
      have put := put_fraction_eval s c e d f sign_one nonneg (ge_of el) (le_of eh) digits positive
        fits
      obtain ⟨quotient, remainder⟩ := split_scaled (wholeOf c e) f (10 ^ d.toNat) positive fits
      have kept : 0 ≤ wholeOf c e * 10 ^ d.toNat + f :=
        Int.add_nonneg (Int.mul_nonneg (whole_nonneg c e nonneg)
          (Int.le_of_lt (Int.pow_pos (by omega)))) positive
      have scale : (10 : Int) ^ d.toNat ≠ 0 := Int.ne_of_gt (Int.pow_pos (by omega))
      have divided := Erlang.erlang.«div/2_nonneg» _ _ kept scale
      have remaindered := Erlang.erlang.«rem/2_nonneg» _ _ kept scale
      have below := value_at_eval 1 (wholeOf c e) 0 (min e 0) (by omega)
      have amount := value_at_eval 1 c e (min e 0) (by omega)
      have above := value_at_eval 1 (wholeOf c e + 1) 0 (min e 0) (by omega)
      have bounds := whole_bounds c e
      simp [«put_fraction_decimal_keeps_whole:ensures/5», decimal_eval, put,
        «fraction_put?/6», decimal_keys_all, power, divided, remaindered, quotient, remainder,
        below, amount, above, bounds, Erlang.erlang.«and/2»]
      """

    # A1: `Money.Arithmetic.add/2` is exact.
    law arithmetic_add_exact(left, right),
      requires: operand?(left) and operand?(right),
      ensures:
        combines?(Arithmetic.add(operand_decimal(left), operand_decimal(right)), left, right, 1),
      proof: ~LEAN"""
      simp only [«arithmetic_add_exact:requires/2», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨left_operand, right_operand⟩ := requires
      obtain ⟨sa, ca, ea, rfl, signed_a, nonneg_a, low_a, high_a⟩ := operand_of left_operand
      obtain ⟨sb, cb, eb, rfl, signed_b, nonneg_b, low_b, high_b⟩ := operand_of right_operand
      obtain ⟨t, sum, signed_t, product⟩ :=
        add_eval sa ca ea sb cb eb signed_a nonneg_a low_a high_a signed_b nonneg_b low_b high_b
      have value := value_at_eval t
        (sa * ca * 10 ^ (ea - min ea eb).toNat + sb * cb * 10 ^ (eb - min ea eb).toNat).natAbs
        (min ea eb) (min ea eb) (by omega)
      have value_a := value_at_eval sa ca ea (min ea eb) (by omega)
      have value_b := value_at_eval sb cb eb (min ea eb) (by omega)
      have keys := decimal_keys_all t
        (sa * ca * 10 ^ (ea - min ea eb).toNat + sb * cb * 10 ^ (eb - min ea eb).toNat).natAbs
        (min ea eb)
      rcases signed_t with rfl | rfl <;>
        simp [«arithmetic_add_exact:ensures/2», «operand_decimal/1», decimal_eval, sum,
          «combines?/4», keys, value, value_a, value_b, product]
      """

    # A1: `Money.Arithmetic.sub/2` is exact.
    law arithmetic_sub_exact(left, right),
      requires: operand?(left) and operand?(right),
      ensures:
        combines?(Arithmetic.sub(operand_decimal(left), operand_decimal(right)), left, right, -1),
      proof: ~LEAN"""
      simp only [«arithmetic_sub_exact:requires/2», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨left_operand, right_operand⟩ := requires
      obtain ⟨sa, ca, ea, rfl, signed_a, nonneg_a, low_a, high_a⟩ := operand_of left_operand
      obtain ⟨sb, cb, eb, rfl, signed_b, nonneg_b, low_b, high_b⟩ := operand_of right_operand
      obtain ⟨t, difference, signed_t, product⟩ :=
        sub_eval sa ca ea sb cb eb signed_a nonneg_a low_a high_a signed_b nonneg_b low_b high_b
      have value := value_at_eval t
        (sa * ca * 10 ^ (ea - min ea eb).toNat - sb * cb * 10 ^ (eb - min ea eb).toNat).natAbs
        (min ea eb) (min ea eb) (by omega)
      have value_a := value_at_eval sa ca ea (min ea eb) (by omega)
      have value_b := value_at_eval sb cb eb (min ea eb) (by omega)
      have keys := decimal_keys_all t
        (sa * ca * 10 ^ (ea - min ea eb).toNat - sb * cb * 10 ^ (eb - min ea eb).toNat).natAbs
        (min ea eb)
      rcases signed_t with rfl | rfl <;>
        simp [«arithmetic_sub_exact:ensures/2», «operand_decimal/1», decimal_eval, difference,
          «combines?/4», keys, value, value_a, value_b, product]
      all_goals exact Int.sub_eq_add_neg
      """

    # A1: `Money.Arithmetic.mult/2` is exact when the product's exponent is in range.
    law arithmetic_mult_exact(left, right),
      requires:
        operand?(left) and operand?(right) and elem(left, 2) + elem(right, 2) >= -6176 and
          elem(left, 2) + elem(right, 2) <= 6144,
      ensures:
        multiplies?(Arithmetic.mult(operand_decimal(left), operand_decimal(right)), left, right),
      proof: ~LEAN"""
      simp only [«arithmetic_mult_exact:requires/2», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨left_operand, right_operand⟩, low⟩, high⟩ := requires
      obtain ⟨sa, ca, ea, rfl, signed_a, nonneg_a, low_a, high_a⟩ := operand_of left_operand
      obtain ⟨sb, cb, eb, rfl, signed_b, nonneg_b, low_b, high_b⟩ := operand_of right_operand
      simp at low high
      have product := mult_eval sa ca ea sb cb eb signed_a nonneg_a low_a high_a signed_b nonneg_b
        low_b high_b (by omega) (by omega)
      have nonneg := Int.mul_nonneg nonneg_a nonneg_b
      rcases signed_a with rfl | rfl <;> rcases signed_b with rfl | rfl <;>
        simp [«arithmetic_mult_exact:ensures/2», «operand_decimal/1», decimal_eval, product,
          «multiplies?/3», decimal_keys_all, nonneg, Int.mul_neg, Int.neg_mul]
      """

    # A3: `Money.Arithmetic.div/2` rounds the quotient to 34 digits, within
    # half a unit in its last place.
    # A2: two monies of different currencies are never added or
    # subtracted, whatever their amounts and format options.
    law arithmetic_refuses_currencies(
          left_currency,
          left_amount,
          left_options,
          right_currency,
          right_amount,
          right_options
        ),
        requires: left_currency != right_currency,
        ensures:
          Arithmetic.add_money(
            money(left_currency, left_amount, left_options),
            money(right_currency, right_amount, right_options)
          ) == {:error, {:different_currencies, left_currency, right_currency}} and
            Arithmetic.sub_money(
              money(left_currency, left_amount, left_options),
              money(right_currency, right_amount, right_options)
            ) == {:error, {:different_currencies, left_currency, right_currency}},
        proof: ~LEAN"""
        have unequal : Erlang.erlang.«/=/2» left_currency right_currency = .ok Lynx.Term.true := by
          simpa [«arithmetic_refuses_currencies:requires/6»] using requires
        have operands : Arithmetic.«money_operands/2»
            (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", left_currency),
              (.atom "amount", left_amount), (.atom "format_options", left_options)])
            (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", right_currency),
              (.atom "amount", right_amount), (.atom "format_options", right_options)]) =
            .ok (.tuple #[.atom "error",
              .tuple #[.atom "different_currencies", left_currency, right_currency]]) := by
          unfold Arithmetic.«money_operands/2»
          simp [Lynx.Term.getMapKeys, unequal]
        simp [«arithmetic_refuses_currencies:ensures/6», Arithmetic.«add_money/2»,
          Arithmetic.«sub_money/2», «money/3», operands]
        """

    # C1: two monies of different currencies are never compared, whatever
    # their amounts and format options.
    law comparison_refuses_currencies(
          left_currency,
          left_amount,
          left_options,
          right_currency,
          right_amount,
          right_options
        ),
        requires: left_currency != right_currency,
        ensures:
          Arithmetic.compare_money(
            money(left_currency, left_amount, left_options),
            money(right_currency, right_amount, right_options)
          ) == {:error, {:different_currencies, left_currency, right_currency}},
        proof: ~LEAN"""
        have unequal : Erlang.erlang.«/=/2» left_currency right_currency = .ok Lynx.Term.true := by
          simpa [«comparison_refuses_currencies:requires/6»] using requires
        have operands : Arithmetic.«money_operands/2»
            (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", left_currency),
              (.atom "amount", left_amount), (.atom "format_options", left_options)])
            (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", right_currency),
              (.atom "amount", right_amount), (.atom "format_options", right_options)]) =
            .ok (.tuple #[.atom "error",
              .tuple #[.atom "different_currencies", left_currency, right_currency]]) := by
          unfold Arithmetic.«money_operands/2»
          simp [Lynx.Term.getMapKeys, unequal]
        simp [«comparison_refuses_currencies:ensures/6», Arithmetic.«compare_money/2», «money/3»,
          operands]
        """

    # M1: a non-empty list of monies of one currency, with finite amounts
    # in range, sums exactly at the lowest exponent, with the last money's
    # format options.
    # N1: negating a money with a finite amount flips the amount's sign,
    # keeping its coefficient and exponent, so the value is negated exactly,
    # and keeps the currency and format options. A zero is positive.
    law negate_money_negates(currency, sign, coef, exp, options),
      requires: sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp),
      ensures:
        Arithmetic.negate_money(money(currency, decimal(sign, coef, exp), options)) ==
          {:ok, money(currency, decimal(negated_sign(sign, coef), coef, exp), options)},
      proof: ~LEAN"""
      simp only [«negate_money_negates:requires/5», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨signed, ci⟩, cn⟩, ei⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      have nonneg := ge_of cn
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      by_cases zero : c = 0
      · subst zero
        rcases sign_one with rfl | rfl <;>
          simp [«negate_money_negates:ensures/5», «money/3», «decimal/3», «negated_sign/2»,
            Arithmetic.«negate_money/1», Arithmetic.«negated/1», Lynx.Term.getMapKeys]
      · have positive : 0 < c := by omega
        rcases sign_one with rfl | rfl <;>
          simp [«negate_money_negates:ensures/5», «money/3», «decimal/3», «negated_sign/2»,
            Arithmetic.«negate_money/1», Arithmetic.«negated/1», Lynx.Term.getMapKeys, zero,
            positive]
      """

    # N2: negating a money with a finite non-zero amount twice gives it back.
    law negate_money_twice(currency, sign, coef, exp, options),
      requires: sign in [1, -1] and is_integer(coef) and coef > 0 and is_integer(exp),
      ensures:
        negated_twice(money(currency, decimal(sign, coef, exp), options)) ==
          {:ok, money(currency, decimal(sign, coef, exp), options)},
      proof: ~LEAN"""
      simp only [«negate_money_twice:requires/5», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨signed, ci⟩, cn⟩, ei⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have positive := gt_of cn
      have nonzero : c ≠ 0 := by omega
      rcases sign_one with rfl | rfl <;>
        simp [«negate_money_twice:ensures/5», «money/3», «decimal/3», «negated_twice/1»,
          Arithmetic.«negate_money/1», Arithmetic.«negated/1», Lynx.Term.getMapKeys, nonzero,
          positive]
      """

    # N3: the absolute value of a money with a finite amount is positive,
    # with the amount's coefficient and exponent, currency and format options.
    law abs_money_absolute(currency, sign, coef, exp, options),
      requires: sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp),
      ensures:
        Arithmetic.abs_money(money(currency, decimal(sign, coef, exp), options)) ==
          {:ok, money(currency, decimal(1, coef, exp), options)},
      proof: ~LEAN"""
      simp only [«abs_money_absolute:requires/5», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨signed, ci⟩, cn⟩, ei⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have nonneg := ge_of cn
      rcases sign_one with rfl | rfl <;>
        simp [«abs_money_absolute:ensures/5», «money/3», «decimal/3»,
          Arithmetic.«abs_money/1», Arithmetic.«absolute/1», Lynx.Term.getMapKeys, nonneg]
      """

    # N4: what is not a map is not a money, and is refused.
    law negate_and_abs_refuse_non_money(value),
      requires: not is_map(value),
      ensures:
        Arithmetic.negate_money(value) == {:error, :not_money} and
          Arithmetic.abs_money(value) == {:error, :not_money},
      proof: ~LEAN"""
      cases value <;>
        simp_all [«negate_and_abs_refuse_non_money:requires/1»,
          «negate_and_abs_refuse_non_money:ensures/1», Erlang.erlang.«is_map/1»,
          Erlang.erlang.«not/1», Arithmetic.«negate_money/1», Arithmetic.«abs_money/1»,
          Lynx.Term.getMapKeys, Lynx.Term.true, Lynx.Term.false]
      """

    law sum_money_exact(currency, entries),
      requires: match?([_ | _], entries) and entries?(entries),
      ensures: summed?(Arithmetic.sum_money(monies(currency, entries)), currency, entries),
      proof: ~LEAN"""
      cases entries <;> simp [«sum_money_exact:requires/2»] at requires
      obtain ⟨xs, same, valid⟩ := entries_of _ requires
      cases xs with
      | nil => simp [entriesTerm] at same
      | cons x xs =>
        simp only [entriesTerm, Lynx.Term.cons.injEq] at same
        obtain ⟨rfl, rfl⟩ := same
        obtain ⟨t', k', signed', nonneg', value, core⟩ := sum_money_eval currency x xs valid
        have monies := monies_eval currency (x :: xs)
        have below : ∀ y ∈ x :: xs, entriesLowest xs x.2.2.1 ≤ y.2.2.1 := by
          intro y member
          simp only [List.mem_cons] at member
          rcases member with rfl | member
          · exact entries_lowest_le xs _
          · exact entries_lowest_le_exp xs _ y member
        have lowest : «entries_lowest/2»
            (.cons (.tuple ⟨[.integer x.1, .integer x.2.1, .integer x.2.2.1, x.2.2.2]⟩)
              (entriesTerm xs)) (.integer x.2.2.1) =
            .ok (.integer (entriesLowest xs x.2.2.1)) := by
          have := entries_lowest_eval (x :: xs) x.2.2.1
          simp only [entriesLowest, Int.min_self] at this
          exact this
        have summed : «entries_sum/2»
            (.cons (.tuple ⟨[.integer x.1, .integer x.2.1, .integer x.2.2.1, x.2.2.2]⟩)
              (entriesTerm xs)) (.integer (entriesLowest xs x.2.2.1)) =
            .ok (.integer (entriesSum (entriesLowest xs x.2.2.1) (x :: xs))) :=
          entries_sum_eval _ (x :: xs) below
        have last : «last_options/2»
            (.cons (.tuple ⟨[.integer x.1, .integer x.2.1, .integer x.2.2.1, x.2.2.2]⟩)
              (entriesTerm xs)) x.2.2.2 = .ok (entriesLast xs x.2.2.2) :=
          entries_last_eval (x :: xs) x.2.2.2
        have monies' : «monies/2» currency (.cons (entryTerm x) (entriesTerm xs)) =
            .ok (appendMonies currency (x :: xs) .nil) := monies
        simp only [«sum_money_exact:ensures/2», monies', core, Lynx.Except.ok_bind]
        simp only [entryTerm]
        rcases signed' with rfl | rfl <;> simp at value <;>
          simp [«summed?/3», money_keys, decimal_keys_all, lowest, summed, last, entriesSum,
            value, Lynx.Term.true]
      """

    # M2: a money of another currency after monies of one currency, with
    # finite amounts in range, is always refused, whatever follows it.
    law sum_money_refuses_currencies(currency, entries, other, amount, options, rest),
      requires: match?([_ | _], entries) and entries?(entries) and currency != other,
      ensures:
        Arithmetic.sum_money(
          concat(monies(currency, entries), [money(other, amount, options) | rest])
        ) ==
          {:error, {:different_currencies, currency, other}},
      proof: ~LEAN"""
      cases entries <;> simp [«sum_money_refuses_currencies:requires/6»] at requires
      obtain ⟨listed, unequal⟩ := requires
      obtain ⟨xs, same, valid⟩ := entries_of _ listed
      cases xs with
      | nil => simp [entriesTerm] at same
      | cons x xs =>
        simp only [entriesTerm, Lynx.Term.cons.injEq] at same
        obtain ⟨rfl, rfl⟩ := same
        have monies : «monies/2» currency (.cons (entryTerm x) (entriesTerm xs)) =
            .ok (appendMonies currency (x :: xs) .nil) := monies_eval currency (x :: xs)
        have joined := concat_monies currency (x :: xs)
          (.cons (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", other),
            (.atom "amount", amount), (.atom "format_options", options)]) rest)
        have refused := sum_money_refuses currency other amount options rest unequal x xs valid
        simp [«sum_money_refuses_currencies:ensures/6», monies, «money/3», joined, refused]
      """

    # C2: two monies of one currency, with finite amounts in range, are
    # ordered as their exact values, whatever their format options.
    law comparison_orders(currency, left, left_options, right, right_options),
      requires: operand?(left) and operand?(right),
      ensures:
        Arithmetic.compare_money(
          money(currency, operand_decimal(left), left_options),
          money(currency, operand_decimal(right), right_options)
        ) == {:ok, exact_order(left, right)},
      proof: ~LEAN"""
      simp only [«comparison_orders:requires/5», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨left_operand, right_operand⟩ := requires
      obtain ⟨sa, ca, ea, rfl, signed_a, nonneg_a, low_a, high_a⟩ := operand_of left_operand
      obtain ⟨sb, cb, eb, rfl, signed_b, nonneg_b, low_b, high_b⟩ := operand_of right_operand
      have same : Erlang.erlang.«/=/2» currency currency = .ok Lynx.Term.false := by
        have equal := Erlang.erlang.«==/2_self» currency
        simp only [Erlang.erlang.«==/2»] at equal
        simp only [Erlang.erlang.«/=/2»]
        split <;> simp_all [Lynx.Term.true, Lynx.Term.false]
      have operands : Arithmetic.«money_operands/2»
          (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", currency),
            (.atom "amount", decimalTerm sa ca ea), (.atom "format_options", left_options)])
          (.map [(.atom "__struct__", .atom "Elixir.Money"), (.atom "currency", currency),
            (.atom "amount", decimalTerm sb cb eb), (.atom "format_options", right_options)]) =
          .ok (.tuple #[.atom "ok", .tuple #[currency, decimalTerm sa ca ea, decimalTerm sb cb eb,
            right_options]]) := by
        unfold Arithmetic.«money_operands/2»
        simp [Lynx.Term.getMapKeys, decimalTerm, same, Erlang.erlang.«and/2»]
      have keys_a : Lynx.Term.getMapKeys [.atom "__struct__", .atom "exp"] (decimalTerm sa ca ea) =
          [.atom "Elixir.Decimal", .integer ea] := by
        simp [Lynx.Term.getMapKeys, decimalTerm]
      have keys_b : Lynx.Term.getMapKeys [.atom "__struct__", .atom "exp"] (decimalTerm sb cb eb) =
          [.atom "Elixir.Decimal", .integer eb] := by
        simp [Lynx.Term.getMapKeys, decimalTerm]
      have left := check_operand_eval sa ca ea signed_a nonneg_a low_a high_a
      have right := check_operand_eval sb cb eb signed_b nonneg_b low_b high_b
      have scaled_a := signed_coef_eval sa ca ea (min ea eb) (by omega)
      have scaled_b := signed_coef_eval sb cb eb (min ea eb) (by omega)
      have value_a := value_at_eval sa ca ea (min ea eb) (by omega)
      have value_b := value_at_eval sb cb eb (min ea eb) (by omega)
      simp [«comparison_orders:ensures/5», «money/3», «operand_decimal/1», decimal_eval,
        Arithmetic.«compare_money/2», operands, Arithmetic.«compare/2», keys_a, keys_b, left, right,
        scaled_a, scaled_b, Arithmetic.«order/2», «exact_order/2», «integer_order/2», value_a,
        value_b]
      generalize sa * ca * 10 ^ (ea - min ea eb).toNat = x
      generalize sb * cb * 10 ^ (eb - min ea eb).toNat = y
      by_cases lt : x < y <;> by_cases gt : y < x <;> simp [lt, gt]
      """

    law arithmetic_div_half_unit(left, right),
      requires: operand?(left) and operand?(right) and elem(right, 1) > 0,
      ensures: divides?(Arithmetic.div(operand_decimal(left), operand_decimal(right)), left, right),
      proof: ~LEAN"""
      simp only [«arithmetic_div_half_unit:requires/2», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨left_operand, right_operand⟩, positive⟩ := requires
      obtain ⟨sa, ca, ea, rfl, signed_a, nonneg_a, low_a, high_a⟩ := operand_of left_operand
      obtain ⟨sb, cb, eb, rfl, signed_b, nonneg_b, low_b, high_b⟩ := operand_of right_operand
      have second : Erlang.erlang.«element/2» (.integer 2)
          (.tuple ⟨[.integer sb, .integer cb, .integer eb]⟩) = .ok (.integer cb) := rfl
      simp only [second, bind, Except.bind] at positive
      replace positive : 0 < cb := by simpa using positive
      have division := div_eval sa ca ea sb cb eb signed_a nonneg_a low_a high_a signed_b positive
        low_b high_b
      obtain ⟨q, x, B, quotient, qlow, qhigh, bx, bi, lower, upper⟩ :=
        quotient_eval (sa * sb) ca cb (ea - eb) nonneg_a positive
      by_cases range : -6176 ≤ x ∧ x ≤ 6144
      · have built := result_ok (sa * sb) q x range.1 range.2
        have product := value_at_eval 1 (q * cb) (x + eb) (min (x + eb) ea) (Int.min_le_left _ _)
        have dividend := value_at_eval 1 ca ea (min (x + eb) ea) (Int.min_le_right _ _)
        have unit := value_at_eval 1 cb (x + eb) (min (x + eb) ea) (Int.min_le_left _ _)
        have top := pow_ten 34 (by omega)
        simp [«arithmetic_div_half_unit:ensures/2», «operand_decimal/1», decimal_eval, division,
          quotient, built, «divides?/3», decimal_keys_all, product, dividend, unit, top, qlow,
          Erlang.erlang.«abs/1»]
        have shifted : x + eb - (B + eb) = x - B := by omega
        have dividend_shifted : ea - (B + eb) = ea - eb - B := by omega
        obtain ⟨scaled_lower, scaled_upper⟩ := scale_down (q * cb) ca cb (x + eb) ea
          (min (x + eb) ea) (B + eb) (by omega) (Int.min_le_left _ _) (Int.min_le_right _ _)
          (by rw [shifted, dividend_shifted]; grind) (by rw [shifted, dividend_shifted]; grind)
        exact ⟨by simpa using qhigh, by omega⟩
      · have refused := result_error (sa * sb) q x range
        simp [«arithmetic_div_half_unit:ensures/2», «operand_decimal/1», decimal_eval, division,
          quotient, refused, «divides?/3»]
      """

    # X1: converting an amount with positive rates is dividing the exact
    # product of the amount and the target rate by the source rate once,
    # so it is within half a unit in the 34th digit of the exact
    # conversion (A3), and the cross rate is the target rate divided by
    # the source rate, likewise.
    law arithmetic_convert_divides(amount, from, to),
      requires:
        operand?(amount) and operand?(from) and operand?(to) and
          positive_rate?(operand_decimal(from)) and positive_rate?(operand_decimal(to)) and
          operand?(product(amount, to)),
      ensures:
        divides?(
          Arithmetic.convert(operand_decimal(amount), operand_decimal(from), operand_decimal(to)),
          product(amount, to),
          from
        ) and
          divides?(Arithmetic.cross_rate(operand_decimal(from), operand_decimal(to)), to, from),
      proof: ~LEAN"""
      have same : ∀ x, Elixir.Money.Arithmetic.«rate?/1» x = «positive_rate?/1» x := by
        intro x
        unfold Elixir.Money.Arithmetic.«rate?/1» «positive_rate?/1»
        rfl
      have canonical : ∀ s c e : Int,
          Lynx.Term.Canonical (.tuple ⟨[.integer s, .integer c, .integer e]⟩) := by
        intro s c e
        apply Lynx.Term.Canonical.tuple
        intro x member
        simp at member
        rcases member with rfl | rfl | rfl <;> exact .integer _
      simp only [«arithmetic_convert_divides:requires/3», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨amount_operand, from_operand⟩, to_operand⟩, from_rate⟩, to_rate⟩,
        product_operand⟩ := requires
      obtain ⟨sa, ca, ea, rfl, signed_a, nonneg_a, low_a, high_a⟩ := operand_of amount_operand
      obtain ⟨sf, cf, ef, rfl, signed_f, nonneg_f, low_f, high_f⟩ := operand_of from_operand
      obtain ⟨st, ct, et, rfl, signed_t, nonneg_t, low_t, high_t⟩ := operand_of to_operand
      simp [«operand_decimal/1», decimal_eval, «positive_rate?/1», decimalTerm,
        Lynx.Term.getMapKeys] at from_rate to_rate
      simp [«product/2»] at product_operand
      have sf_one : sf = 1 := by
        rcases signed_f with h | h
        · exact h
        · subst h
          simp at from_rate
      have st_one : st = 1 := by
        rcases signed_t with h | h
        · exact h
        · subst h
          simp at to_rate
      subst sf_one st_one
      have cf_pos : 0 < cf := by
        by_cases h : 0 < cf
        · exact h
        · simp [h, Lynx.Except.andAlso] at from_rate
      have ct_pos : 0 < ct := by
        by_cases h : 0 < ct
        · exact h
        · simp [h, Lynx.Except.andAlso] at to_rate
      obtain ⟨sp, cp, ep, same_product, signed_p, nonneg_p, low_p, high_p⟩ := operand_of product_operand
      simp at same_product
      obtain ⟨rfl, rfl, rfl⟩ := same_product
      simp only [Int.mul_one] at product_operand
      have rate_from : «positive_rate?/1» (decimalTerm 1 cf ef) = .ok (.atom "true") := by
        simp [«positive_rate?/1», decimalTerm, Lynx.Term.getMapKeys, cf_pos, Lynx.Except.andAlso]
      have rate_to : «positive_rate?/1» (decimalTerm 1 ct et) = .ok (.atom "true") := by
        simp [«positive_rate?/1», decimalTerm, Lynx.Term.getMapKeys, ct_pos, Lynx.Except.andAlso]
      have product := mult_eval sa ca ea 1 ct et signed_a nonneg_a low_a high_a (by simp) nonneg_t
        low_t high_t low_p high_p
      simp only [Int.mul_one] at product
      have second : ∀ s c e : Int, Erlang.erlang.«element/2» (.integer 2)
          (.tuple ⟨[.integer s, .integer c, .integer e]⟩) = .ok (.integer c) := fun _ _ _ => rfl
      have converted := «arithmetic_div_half_unit/2»
        (.tuple ⟨[.integer sa, .integer (ca * ct), .integer (ea + et)]⟩)
        (.tuple ⟨[.integer 1, .integer cf, .integer ef]⟩) (canonical _ _ _) (canonical _ _ _)
        (by simp [«arithmetic_div_half_unit:requires/2», product_operand, from_operand, second,
              cf_pos, Lynx.Term.true, Lynx.Except.andAlso])
      have crossed := «arithmetic_div_half_unit/2»
        (.tuple ⟨[.integer 1, .integer ct, .integer et]⟩)
        (.tuple ⟨[.integer 1, .integer cf, .integer ef]⟩) (canonical _ _ _) (canonical _ _ _)
        (by simp [«arithmetic_div_half_unit:requires/2», to_operand, from_operand, second,
              cf_pos, Lynx.Term.true, Lynx.Except.andAlso])
      simp only [«arithmetic_div_half_unit:ensures/2», «operand_decimal/1»,
        decimal_eval] at converted crossed
      simp [«arithmetic_convert_divides:ensures/3», «operand_decimal/1», decimal_eval, «product/2»,
        Elixir.Money.Arithmetic.«convert/3», Elixir.Money.Arithmetic.«cross_rate/2»,
        Elixir.Money.Arithmetic.«check_rate/1», same, rate_from, rate_to, product,
        Lynx.Except.andAlso]
      have tuple_eq : ∀ a b c : Lynx.Term, (#[a, b, c] : Array Lynx.Term) = ⟨[a, b, c]⟩ :=
        fun _ _ _ => rfl
      simp only [bind, Except.bind, tuple_eq] at converted crossed ⊢
      generalize Elixir.Money.Arithmetic.«div/2» (decimalTerm sa (ca * ct) (ea + et))
        (decimalTerm 1 cf ef) = first at converted ⊢
      generalize Elixir.Money.Arithmetic.«div/2» (decimalTerm 1 ct et) (decimalTerm 1 cf ef) =
        second_quotient at crossed ⊢
      cases first with
      | error e => simp at converted
      | ok quotient =>
        cases second_quotient with
        | error e => simp at crossed
        | ok rate =>
          simp only at converted crossed ⊢
          rw [converted]
          simp [Lynx.Term.true, crossed]
      """

    # X2: a rate that is not a positive finite decimal is always refused,
    # whatever the amount and the other rate.
    law arithmetic_convert_refuses_rates(amount, from, to),
      requires: not (positive_rate?(from) and positive_rate?(to)),
      ensures:
        Arithmetic.convert(amount, from, to) == {:error, :invalid_rate} and
          Arithmetic.cross_rate(from, to) == {:error, :invalid_rate},
      proof: ~LEAN"""
      have same : ∀ x, Elixir.Money.Arithmetic.«rate?/1» x = «positive_rate?/1» x := by
        intro x
        unfold Elixir.Money.Arithmetic.«rate?/1» «positive_rate?/1»
        rfl
      simp only [«arithmetic_convert_refuses_rates:requires/3»] at requires
      simp only [«arithmetic_convert_refuses_rates:ensures/3», Elixir.Money.Arithmetic.«convert/3»,
        Elixir.Money.Arithmetic.«cross_rate/2», Elixir.Money.Arithmetic.«check_rate/1», same]
      generalize «positive_rate?/1» «from» = rf at requires ⊢
      generalize «positive_rate?/1» to = rt at requires ⊢
      cases rf with
      | error e => simp at requires
      | ok tf =>
        simp only [bind, Except.bind] at requires ⊢
        split at requires
        · simp [Lynx.Term.isMember, Lynx.Except.andAlso]
        · cases rt with
          | error e => simp at requires
          | ok tt =>
            simp only at requires
            have negated : tt = .atom "false" := by
              unfold Erlang.erlang.«not/1» at requires
              split at requires <;> simp_all [Lynx.Term.true]
            subst negated
            simp [Lynx.Term.isMember, Lynx.Except.andAlso]
        · simp at requires
      """

    # Z1: the credit is rounded once from its exact value.
    law credit_prorates(sign, coef, exp, remaining, plan_days, digits, increment, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
          exp >= -6176 and exp <= 6144 and is_integer(remaining) and is_integer(plan_days) and
          plan_days >= 1 and is_integer(digits) and digits >= 0 and is_integer(increment) and
          increment > 0 and mode?(mode),
      ensures:
        prorated?(
          Proration.credit(
            decimal(sign, coef, exp),
            remaining,
            plan_days,
            digits,
            increment,
            mode
          ),
          {sign * coef * remaining, exp, plan_days},
          digits,
          increment,
          mode
        ),
      proof: ~LEAN"""
      simp only [«credit_prorates:requires/8», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, ea⟩, eb⟩, ri⟩, pi⟩, pp⟩, di⟩, dn⟩, ii⟩, ip⟩, moded⟩ :=
        requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨r, rfl⟩ := integer_of ri
      obtain ⟨p, rfl⟩ := integer_of pi
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨m, rfl, named⟩ := mode_of moded
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have days := ge_of pp
      have positive := gt_of ip
      have credited := credit_eval m named s c e r p d i sign_one (ge_of cn) (ge_of ea) (le_of eb)
        days (ge_of dn) positive
      have shaped := prorated_eval m named (s * c * r) e p d i days positive
      simp [«credit_prorates:ensures/8», decimal_eval, credited, shaped]
      """

    # Z2: for a price that is not negative and from none to all of the days
    # remaining, the credit is not negative and is at most the price rounded
    # in the same mode.
    law credit_within_price(coef, exp, remaining, plan_days, digits, increment, mode),
      requires:
        is_integer(coef) and coef >= 0 and is_integer(exp) and exp >= -6176 and exp <= 6144 and
          is_integer(remaining) and remaining >= 0 and is_integer(plan_days) and
          plan_days >= 1 and remaining <= plan_days and is_integer(digits) and digits >= 0 and
          is_integer(increment) and increment > 0 and mode?(mode),
      ensures:
        within_price?(
          Proration.credit(
            decimal(1, coef, exp),
            remaining,
            plan_days,
            digits,
            increment,
            mode
          ),
          Rounding.round_decimal(decimal(1, coef, exp), digits, increment, mode)
        ),
      proof: ~LEAN"""
      simp only [«credit_within_price:requires/7», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨ci, cn⟩, ei⟩, ea⟩, eb⟩, ri⟩, rn⟩, pi⟩, pp⟩, within⟩, di⟩, dn⟩, ii⟩, ip⟩,
        moded⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨r, rfl⟩ := integer_of ri
      obtain ⟨p, rfl⟩ := integer_of pi
      obtain ⟨d, rfl⟩ := integer_of di
      obtain ⟨i, rfl⟩ := integer_of ii
      obtain ⟨m, rfl, named⟩ := mode_of moded
      have nonneg := ge_of cn
      have left := ge_of rn
      have positive := gt_of ip
      have product : 0 ≤ c * r := Int.mul_nonneg nonneg left
      have credited := credit_eval m named 1 c e r p d i (Or.inl rfl) nonneg (ge_of ea) (le_of eb)
        (ge_of pp) (ge_of dn) positive
      have sign : signOf (1 * c * r) = 1 := by
        rw [Int.one_mul]
        unfold signOf
        split
        · omega
        · rfl
      have size : ((1 * c * r).natAbs : Int) = c * r := by
        rw [Int.one_mul]
        omega
      rw [sign, size] at credited
      have priced := round_decimal_eval m named 1 c e d i (Or.inl rfl) nonneg (le_of eb) (ge_of dn)
        positive
      have most := credit_at_most m named c e r p d i nonneg left (le_of within) (ge_of pp) positive
      have least := quotient_nonneg m 1 (c * r) e d i p product positive (ge_of pp)
      simp only [decimalTerm] at credited priced
      simp [«credit_within_price:ensures/7», «decimal/3», «within_price?/2», credited, priced,
        Lynx.Term.getMapKeys, most, least]
      """

    # Z3: changing to a plan with the same price and the same days gives back
    # exactly the days remaining, in every mode.
    law credit_days_same_plan(sign, coef, exp, remaining, plan_days, mode),
      requires:
        sign in [1, -1] and is_integer(coef) and coef >= 1 and is_integer(exp) and
          exp >= -6176 and exp <= 6144 and is_integer(remaining) and is_integer(plan_days) and
          plan_days >= 1 and mode?(mode),
      ensures:
        Proration.credit_days(
          decimal(sign, coef, exp),
          remaining,
          plan_days,
          decimal(sign, coef, exp),
          plan_days,
          mode
        ) == {:ok, remaining},
      proof: ~LEAN"""
      simp only [«credit_days_same_plan:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, ci⟩, cn⟩, ei⟩, ea⟩, eb⟩, ri⟩, pi⟩, pp⟩, moded⟩ := requires
      obtain ⟨c, rfl⟩ := integer_of ci
      obtain ⟨e, rfl⟩ := integer_of ei
      obtain ⟨r, rfl⟩ := integer_of ri
      obtain ⟨p, rfl⟩ := integer_of pi
      obtain ⟨m, rfl, named⟩ := mode_of moded
      obtain ⟨s, rfl, sign_one⟩ : ∃ s : Int, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
        rcases sign_of signed with h | h <;> exact ⟨_, h, by simp⟩
      have priced := ge_of cn
      have days := ge_of pp
      have nonneg : 0 ≤ c := by omega
      have cost : s * c * p ≠ 0 := by
        have price : s * c ≠ 0 := Int.mul_ne_zero (by omega) (by omega)
        exact Int.mul_ne_zero price (by omega)
      have funded := credit_days_eval m named s c e r p s c e p sign_one nonneg (ge_of ea) (le_of eb)
        sign_one nonneg (ge_of ea) (le_of eb) days days
      have value : s * c * r * p * powerOver e e = r * (s * c * p) := by
        rw [powerOver_self, Int.mul_one, Int.mul_comm (s * c) r, Int.mul_assoc]
      rw [value, powerOver_self, Int.mul_one, days_funded_eval m named _ _ cost,
        ratio_whole m _ r cost] at funded
      simp [«credit_days_same_plan:ensures/6», decimal_eval, funded]
      """

    # Z5: the credit days are the value of the days remaining over the new
    # plan's daily price, rounded once from their exact quotient. The value
    # and the cost are compared as integers at the lower of the two exponents.
    law credit_days_prorates(price, remaining, plan_days, new_price, new_plan_days, mode),
      requires:
        operand?(price) and operand?(new_price) and elem(new_price, 1) >= 1 and
          is_integer(remaining) and is_integer(plan_days) and plan_days >= 1 and
          is_integer(new_plan_days) and new_plan_days >= 1 and mode?(mode),
      ensures:
        funds?(
          Proration.credit_days(
            operand_decimal(price),
            remaining,
            plan_days,
            operand_decimal(new_price),
            new_plan_days,
            mode
          ),
          operand_value(price, operand_lowest(price, new_price)) * remaining * new_plan_days,
          operand_value(new_price, operand_lowest(price, new_price)) * plan_days,
          mode
        ),
      proof: ~LEAN"""
      simp only [«credit_days_prorates:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨left, right⟩, priced⟩, ri⟩, pi⟩, pp⟩, ni⟩, np⟩, moded⟩ := requires
      obtain ⟨s, c, e, rfl, signed, nonneg, above, bounded⟩ := operand_of left
      obtain ⟨s', c', e', rfl, signed', nonneg', above', bounded'⟩ := operand_of right
      obtain ⟨r, rfl⟩ := integer_of ri
      obtain ⟨p, rfl⟩ := integer_of pi
      obtain ⟨n, rfl⟩ := integer_of ni
      obtain ⟨m, rfl, named⟩ := mode_of moded
      have days := ge_of pp
      have days' := ge_of np
      have funded := credit_days_eval m named s c e r p s' c' e' n signed nonneg above bounded signed'
        nonneg' above' bounded' days days'
      have price : 1 ≤ c' := by simpa using priced
      have cost : s' * c' * p * powerOver e' e ≠ 0 := by
        have power := powerOver_positive e' e
        have price' : s' * c' ≠ 0 := Int.mul_ne_zero (by omega) (by omega)
        exact Int.mul_ne_zero (Int.mul_ne_zero price' (by omega)) (by omega)
      rw [days_funded_eval m named _ _ cost] at funded
      have chosen := funds_eval m named (s * c * r * n * powerOver e e') _ cost
      have value1 := value_at_eval s c e (min e e') (by omega)
      have value2 := value_at_eval s' c' e' (min e e') (by omega)
      have order1 : s * c * 10 ^ (e - min e e').toNat * r * n = s * c * r * n * powerOver e e' := by
        unfold powerOver
        simp only [Int.mul_assoc, Int.mul_comm, Int.mul_left_comm]
      have order2 : s' * c' * 10 ^ (e' - min e e').toNat * p = s' * c' * p * powerOver e' e := by
        unfold powerOver
        rw [Int.min_comm e e', Int.mul_right_comm]
      simp [«credit_days_prorates:ensures/6», «operand_decimal/1», «operand_lowest/2»,
        «operand_value/2», decimal_eval, funded, value1, value2, order1, order2, chosen]
      """

    # Z4: a free plan has no days to give for a value, and gives none for no
    # value.
    law credit_days_free_plan(price, remaining, plan_days, new_price, new_plan_days, mode),
      requires:
        operand?(price) and operand?(new_price) and elem(new_price, 1) == 0 and
          is_integer(remaining) and is_integer(plan_days) and plan_days >= 1 and
          is_integer(new_plan_days) and new_plan_days >= 1 and mode?(mode),
      ensures:
        Proration.credit_days(
          operand_decimal(price),
          remaining,
          plan_days,
          operand_decimal(new_price),
          new_plan_days,
          mode
        ) == free_plan_days(elem(price, 1) * remaining),
      proof: ~LEAN"""
      simp only [«credit_days_free_plan:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨left, right⟩, free⟩, ri⟩, pi⟩, pp⟩, ni⟩, np⟩, moded⟩ := requires
      obtain ⟨s, c, e, rfl, signed, nonneg, above, bounded⟩ := operand_of left
      obtain ⟨s', c', e', rfl, signed', nonneg', above', bounded'⟩ := operand_of right
      obtain ⟨r, rfl⟩ := integer_of ri
      obtain ⟨p, rfl⟩ := integer_of pi
      obtain ⟨n, rfl⟩ := integer_of ni
      obtain ⟨m, rfl, named⟩ := mode_of moded
      have days := ge_of pp
      have days' := ge_of np
      have funded := credit_days_eval m named s c e r p s' c' e' n signed nonneg above bounded signed'
        nonneg' above' bounded' days days'
      have price : c' = 0 := by simpa using free
      subst price
      have power := powerOver_positive e e'
      have worth : s * c * r * n * powerOver e e' = 0 ↔ c * r = 0 := by
        simp only [Int.mul_eq_zero]
        omega
      by_cases zero : c * r = 0
      · rw [worth.mpr zero] at funded
        simp [«credit_days_free_plan:ensures/6», «operand_decimal/1», decimal_eval, funded, zero,
          Proration.«days_funded/3», «free_plan_days/1»]
      · have some := mt worth.mp zero
        generalize s * c * r * n * powerOver e e' = value at funded some
        simp [«credit_days_free_plan:ensures/6», «operand_decimal/1», decimal_eval, funded, zero, some,
          Proration.«days_funded/3», «free_plan_days/1»]
      """

    # Z4: whatever terms they are given, arguments outside their ranges are an
    # error rather than an exception.
    law credit_refuses_invalid_arguments(
          price,
          remaining,
          plan_days,
          digits,
          increment,
          mode
        ),
        requires:
          not (price?(price) and is_integer(remaining) and is_integer(plan_days) and
                 plan_days >= 1 and is_integer(digits) and digits >= 0 and
                 is_integer(increment) and increment > 0 and mode?(mode)),
        ensures:
          invalid_error?(Proration.credit(price, remaining, plan_days, digits, increment, mode)),
        proof: ~LEAN"""
        rcases credit_guarded price remaining plan_days digits increment mode with
          ⟨priced, r, p, d, i, m, rfl, rfl, rfl, rfl, rfl, days, digits, positive, named⟩ | refused
        · simp [«credit_refuses_invalid_arguments:requires/6», priced_eval priced, mode_eval named, days,
            digits, positive, Erlang.erlang.«not/1»] at requires
        · simp [«credit_refuses_invalid_arguments:ensures/6», refused, «invalid_error?/1»]
        """

    law credit_days_refuses_invalid_arguments(
          price,
          remaining,
          plan_days,
          new_price,
          new_plan_days,
          mode
        ),
        requires:
          not (price?(price) and is_integer(remaining) and is_integer(plan_days) and
                 plan_days >= 1 and price?(new_price) and is_integer(new_plan_days) and
                 new_plan_days >= 1 and mode?(mode)),
        ensures:
          invalid_error?(
            Proration.credit_days(price, remaining, plan_days, new_price, new_plan_days, mode)
          ),
        proof: ~LEAN"""
        rcases credit_days_guarded price remaining plan_days new_price new_plan_days mode with
          ⟨priced, priced', r, p, n, m, rfl, rfl, rfl, rfl, days, days', named⟩ | refused
        · simp [«credit_days_refuses_invalid_arguments:requires/6», priced_eval priced,
            priced_eval priced', mode_eval named, days, days', Erlang.erlang.«not/1»] at requires
        · simp [«credit_days_refuses_invalid_arguments:ensures/6», refused, «invalid_error?/1»]
        """
  end
end
