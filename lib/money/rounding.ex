defmodule Money.Rounding do
  @moduledoc """
  Rounds a decimal amount to a multiple of a rounding increment, with
  integers alone.

  `round_decimal/4` is the core of `Money.round/2`, which resolves the
  digits, the increment and the rounding mode from the currency and the
  options and turns this module's errors into messages. It rounds once,
  straight to the multiple of the increment that the rounding mode
  chooses for the amount itself, and does not read the caller's
  `Decimal.Context`, so the result is exact for an amount of any width.

  Being a pure function of its arguments, it is also what the Lynx laws
  in `laws/` state properties of.

  """

  # Decimal's default emax: an amount with a larger exponent is refused,
  # so that `10` is never raised to a power beyond it.
  @maximum_exponent 6144

  # Decimal's default etiny, `Money.Arithmetic`'s smallest exponent:
  # `split_decimal/5` refuses an amount below it, so that the remainder
  # never raises `10` to a huge power.
  @minimum_exponent -6176

  @rounding_modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  # Money's default rounding is always banker's rounding.
  @default_rounding_mode :half_even

  # The most digits an amount is rounded to: Decimal's default emax less
  # one, so that `10` raised to the digits stays within it.
  @maximum_digits 6143

  @typedoc "A rounding mode, as in `Decimal.Context`."
  @type rounding_mode :: :down | :half_up | :half_even | :ceiling | :floor | :half_down | :up

  @typedoc "The reason a function of this module returns an error."
  @type reason ::
          :infinite_amount
          | :exponent_out_of_range
          | :invalid_arguments
          | :zero_portions
          | {:invalid_digits, term()}
          | {:invalid_currency_digits, term()}
          | {:invalid_increment, term()}
          | {:invalid_rounding_mode, term()}
          | {:invalid_currency, term()}

  @doc """
  Rounds a decimal to a multiple of `increment` units of its last
  digit, keeping `digits` fraction digits.

  ### Arguments

  * `amount` is a `t:Decimal.t/0`.

  * `digits` is the number of fraction digits of the result, a
    non-negative integer.

  * `increment` is the rounding increment in units of the last digit,
    a positive integer: `5` with two digits rounds to multiples of
    `0.05`, and `1` to the last digit.

  * `rounding_mode` is one of `:down`, `:half_up`, `:half_even`,
    `:ceiling`, `:floor`, `:half_down` or `:up`.

  ### Returns

  * `{:ok, rounded}` where `rounded` has exponent `-digits` and the
    sign of `amount`, or `amount` unchanged when it is NaN, or

  * `{:error, reason}` for an infinite amount, an exponent above 6144,
    or arguments outside the ranges above.

  ### Examples

      iex> Money.Rounding.round_decimal(Decimal.new("1.749"), 2, 50, :half_even)
      {:ok, Decimal.new("1.50")}

      iex> Money.Rounding.round_decimal(Decimal.new("-2.5"), 0, 1, :half_even)
      {:ok, Decimal.new("-2")}

  """
  @spec round_decimal(Decimal.t(), non_neg_integer(), pos_integer(), rounding_mode()) ::
          {:ok, Decimal.t()} | {:error, reason()}
  def round_decimal(%Decimal{coef: :NaN} = amount, _digits, _increment, _rounding_mode) do
    {:ok, amount}
  end

  def round_decimal(%Decimal{coef: :inf}, _digits, _increment, _rounding_mode) do
    {:error, :infinite_amount}
  end

  def round_decimal(%Decimal{exp: exp}, _digits, _increment, _rounding_mode)
      when is_integer(exp) and exp > @maximum_exponent do
    {:error, :exponent_out_of_range}
  end

  def round_decimal(%Decimal{sign: sign, coef: coef, exp: exp}, digits, increment, rounding_mode)
      when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
             is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0 and
             rounding_mode in @rounding_modes do
    {numerator, denominator} = scaled_fraction(coef, exp + digits, increment)
    quotient = Kernel.div(numerator, denominator)
    twice_remainder = 2 * rem(numerator, denominator)
    away = increments_away(rounding_mode, sign, quotient, twice_remainder, denominator)

    {:ok, %Decimal{sign: sign, coef: (quotient + away) * increment, exp: -digits}}
  end

  def round_decimal(_amount, _digits, _increment, _rounding_mode) do
    {:error, :invalid_arguments}
  end

  @doc """
  Rounds a decimal as `round_decimal/4` does and returns the result as
  an integer count of units of `10^-digits`, with the remainder.

  The remainder is the amount less the rounded amount, computed
  exactly. Its exponent is the smaller of the amount's exponent and
  that of the rounded amount without its trailing zeros, as
  `Money.sub/2` gives for the amount less the normalized rounded
  amount.

  ### Arguments

  * `amount` is a `t:Decimal.t/0`.

  * `digits`, `increment` and `rounding_mode` are as for
    `round_decimal/4`.

  ### Returns

  * `{:ok, {integer, remainder}}` where `integer × 10^-digits` is the
    rounded amount and `remainder` is a `t:Decimal.t/0`, or

  * `{:error, reason}` for a NaN or infinite amount, an exponent
    outside -6176 to 6144, or arguments outside the ranges of
    `round_decimal/4`.

  ### Examples

      iex> Money.Rounding.integer_exp_decimal(Decimal.new("200.012356"), 2, 1, :half_even)
      {:ok, {20001, Decimal.new("0.002356")}}

      iex> Money.Rounding.integer_exp_decimal(Decimal.new("200.1"), 2, 1, :half_even)
      {:ok, {20010, Decimal.new("0.0")}}

  """
  @spec integer_exp_decimal(Decimal.t(), non_neg_integer(), pos_integer(), rounding_mode()) ::
          {:ok, {integer(), Decimal.t()}} | {:error, reason() | :not_finite}
  def integer_exp_decimal(%Decimal{coef: :NaN}, _digits, _increment, _rounding_mode) do
    {:error, :not_finite}
  end

  def integer_exp_decimal(amount, digits, increment, rounding_mode) do
    with {:ok, %Decimal{sign: sign, coef: coef} = rounded} <-
           round_decimal(amount, digits, increment, rounding_mode),
         {:ok, remainder} <- Money.Arithmetic.sub(amount, strip_zeros(rounded, amount)) do
      {:ok, {sign * coef, remainder}}
    end
  end

  @doc """
  Keeps the integer part of a decimal, truncated towards zero, and sets
  its fraction to `fraction` units of `10^-digits`.

  ### Arguments

  * `amount` is a finite `t:Decimal.t/0` with an exponent from -6176 to
    6144.

  * `digits` is the number of fraction digits of the result, a
    non-negative integer.

  * `fraction` is an integer from `0` to `10^digits - 1`.

  ### Returns

  * `{:ok, decimal}` with the amount's sign and exponent `-digits`, or

  * `{:error, :invalid_fraction}` for a fraction outside that range, or

  * `{:error, :exponent_out_of_range}` for an exponent outside -6176 to
    6144, or

  * `{:error, :invalid_arguments}` for an amount that is not finite or
    digits that are not a non-negative integer.

  ### Examples

      iex> Money.Rounding.put_fraction_decimal(Decimal.new("-2.49"), 2, 99)
      {:ok, Decimal.new("-2.99")}

      iex> Money.Rounding.put_fraction_decimal(Decimal.new("2.4"), 3, 50)
      {:ok, Decimal.new("2.050")}

  """
  @spec put_fraction_decimal(Decimal.t(), non_neg_integer(), non_neg_integer()) ::
          {:ok, Decimal.t()} | {:error, reason() | :invalid_fraction}
  def put_fraction_decimal(amount, digits, fraction) when is_integer(digits) and digits >= 0 do
    scale = Integer.pow(10, digits)

    if is_integer(fraction) and fraction >= 0 and fraction < scale do
      put_fraction_whole(whole_part(amount), scale, digits, fraction)
    else
      {:error, :invalid_fraction}
    end
  end

  def put_fraction_decimal(_amount, _digits, _fraction) do
    {:error, :invalid_arguments}
  end

  defp put_fraction_whole({:ok, sign, whole}, scale, digits, fraction) do
    {:ok, %Decimal{sign: sign, coef: whole * scale + fraction, exp: -digits}}
  end

  defp put_fraction_whole(error, _scale, _digits, _fraction) do
    error
  end

  # The magnitude of a decimal's integer part, truncated towards zero,
  # with its sign.
  defp whole_part(%Decimal{sign: sign, coef: coef, exp: exp})
       when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
              exp >= 0 and exp <= @maximum_exponent do
    {:ok, sign, coef * Integer.pow(10, exp)}
  end

  defp whole_part(%Decimal{sign: sign, coef: coef, exp: exp})
       when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
              exp < 0 and exp >= @minimum_exponent do
    {:ok, sign, Kernel.div(coef, Integer.pow(10, -exp))}
  end

  defp whole_part(%Decimal{sign: sign, coef: coef, exp: exp})
       when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) do
    {:error, :exponent_out_of_range}
  end

  defp whole_part(_amount) do
    {:error, :invalid_arguments}
  end

  # The rounded amount without the trailing zeros of its coefficient,
  # but never past the amount's exponent, beyond which they cannot
  # change the remainder's exponent. A zero has exponent 0, as
  # `Decimal.normalize/1` gives it.
  defp strip_zeros(%Decimal{sign: sign, coef: 0}, _amount) do
    %Decimal{sign: sign, coef: 0, exp: 0}
  end

  defp strip_zeros(%Decimal{sign: sign, coef: coef, exp: exp}, %Decimal{exp: limit}) do
    strip_zeros(sign, coef, exp, limit)
  end

  defp strip_zeros(sign, coef, exp, limit) when exp < limit and rem(coef, 10) == 0 do
    strip_zeros(sign, Kernel.div(coef, 10), exp + 1, limit)
  end

  defp strip_zeros(sign, coef, exp, _limit) do
    %Decimal{sign: sign, coef: coef, exp: exp}
  end

  @doc """
  Rounds a decimal divided by a positive integer to a multiple of
  `increment` units of its last digit, keeping `digits` fraction
  digits.

  The quotient is never formed: the amount's exact fraction over the
  rounding unit has its denominator multiplied by `parts`, so the
  result is the multiple the rounding mode chooses for the exact
  quotient, for an amount of any width.

  ### Arguments

  * `amount` is a `t:Decimal.t/0`.

  * `parts` is the divisor, a positive integer.

  * `digits`, `increment` and `rounding_mode` are as for
    `round_decimal/4`.

  ### Returns

  * `{:ok, rounded}` where `rounded` has exponent `-digits` and the
    sign of `amount`, or `amount` unchanged when it is NaN, or

  * `{:error, reason}` for an infinite amount, an exponent above 6144,
    or arguments outside their ranges.

  ### Example

      iex> Money.Rounding.round_quotient(Decimal.new("200"), 3, 2, 1, :half_even)
      {:ok, Decimal.new("66.67")}

  """
  @spec round_quotient(
          Decimal.t(),
          pos_integer(),
          non_neg_integer(),
          pos_integer(),
          rounding_mode()
        ) :: {:ok, Decimal.t()} | {:error, reason()}
  def round_quotient(%Decimal{coef: :NaN} = amount, _parts, _digits, _increment, _rounding_mode) do
    {:ok, amount}
  end

  def round_quotient(%Decimal{coef: :inf}, _parts, _digits, _increment, _rounding_mode) do
    {:error, :infinite_amount}
  end

  def round_quotient(%Decimal{exp: exp}, _parts, _digits, _increment, _rounding_mode)
      when is_integer(exp) and exp > @maximum_exponent do
    {:error, :exponent_out_of_range}
  end

  def round_quotient(_amount, parts, _digits, _increment, _rounding_mode)
      when not is_integer(parts) or parts < 1 do
    {:error, :invalid_arguments}
  end

  def round_quotient(
        %Decimal{sign: sign, coef: coef, exp: exp},
        parts,
        digits,
        increment,
        rounding_mode
      )
      when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
             is_integer(digits) and digits >= 0 and is_integer(increment) and increment > 0 and
             rounding_mode in @rounding_modes do
    # The shortcut in `scaled_fraction/3` stays exact: an amount below a
    # hundredth of an increment, divided by `parts`, is still below it.
    {numerator, unit} = scaled_fraction(coef, exp + digits, increment)
    denominator = unit * parts
    quotient = Kernel.div(numerator, denominator)
    twice_remainder = 2 * rem(numerator, denominator)
    away = increments_away(rounding_mode, sign, quotient, twice_remainder, denominator)

    {:ok, %Decimal{sign: sign, coef: (quotient + away) * increment, exp: -digits}}
  end

  def round_quotient(_amount, _parts, _digits, _increment, _rounding_mode) do
    {:error, :invalid_arguments}
  end

  @doc """
  Splits a decimal into `parts` equal shares rounded to the currency's
  unit, and the remainder left over.

  The share is `round_quotient/5` of the amount. When the rounding mode
  chooses a share that leaves a remainder of the other sign from the
  amount, the share is rounded towards zero, with `:down`, instead.
  The remainder is computed with integers, exactly.

  ### Arguments

  * `amount` is a `t:Decimal.t/0`.

  * `parts` is the number of shares, a positive integer.

  * `digits`, `increment` and `rounding_mode` are as for
    `round_decimal/4`.

  ### Returns

  * `{:ok, {share, remainder}}` where `share` is a multiple of the
    rounding unit with exponent `-digits` and the sign of `amount`,
    `parts` shares and the remainder add up to `amount` exactly, and
    the remainder has the sign of `amount` and is less than one unit
    for each part. A zero remainder is positive. A NaN amount gives
    `{:ok, {amount, amount}}`, or

  * `{:error, reason}` for an infinite amount, an exponent outside
    -6176 to 6144, or arguments outside their ranges.

  ### Examples

      iex> Money.Rounding.split_decimal(Decimal.new("200"), 3, 2, 1, :half_even)
      {:ok, {Decimal.new("66.66"), Decimal.new("0.02")}}

      iex> Money.Rounding.split_decimal(Decimal.new("-200"), 3, 2, 1, :half_even)
      {:ok, {Decimal.new("-66.66"), Decimal.new("-0.02")}}

  """
  @spec split_decimal(
          Decimal.t(),
          pos_integer(),
          non_neg_integer(),
          pos_integer(),
          rounding_mode()
        ) :: {:ok, {Decimal.t(), Decimal.t()}} | {:error, reason()}
  def split_decimal(%Decimal{coef: :NaN} = amount, _parts, _digits, _increment, _rounding_mode) do
    {:ok, {amount, amount}}
  end

  def split_decimal(%Decimal{exp: exp}, _parts, _digits, _increment, _rounding_mode)
      when is_integer(exp) and exp < @minimum_exponent do
    {:error, :exponent_out_of_range}
  end

  def split_decimal(amount, parts, digits, increment, rounding_mode) do
    with {:ok, share} <- round_quotient(amount, parts, digits, increment, rounding_mode) do
      if difference(amount, parts, share) < 0 do
        split_down(amount, parts, digits, increment)
      else
        {:ok, {share, remainder(amount, parts, share)}}
      end
    end
  end

  defp split_down(amount, parts, digits, increment) do
    with {:ok, share} <- round_quotient(amount, parts, digits, increment, :down) do
      {:ok, {share, remainder(amount, parts, share)}}
    end
  end

  @doc """
  Spreads a decimal across portions in proportion to them, in shares
  rounded to the currency's unit that add up to the rounded amount.

  The amount is rounded with `round_decimal/4`. Starting with the last
  portion, each share is what is still to spread less what the portions
  before it should receive, rounded with the rounding mode, and the
  first portion receives what is left. Everything is computed with
  integers, exactly, so no quotient is ever rounded to a precision.

  ### Arguments

  * `amount` is a `t:Decimal.t/0`.

  * `portions` is a non-empty list of finite `t:Decimal.t/0` that do
    not sum to zero.

  * `digits`, `increment` and `rounding_mode` are as for
    `round_decimal/4`.

  ### Returns

  * `{:ok, shares}` with one share for each portion, in their order,
    each a multiple of the rounding unit with exponent `-digits`, that
    add up exactly to the amount rounded with `round_decimal/4`, or

  * `{:error, reason}` for an infinite or NaN amount, an amount's
    exponent above 6144, a portion's exponent outside -6176 to 6144,
    portions that sum to zero (`:zero_portions`), portions that are
    empty or not finite, or arguments outside their ranges.

  ### Example

      iex> portions = [Decimal.new(1), Decimal.new(1), Decimal.new(1)]
      iex> Money.Rounding.spread_decimal(Decimal.new("2"), portions, 2, 1, :half_even)
      {:ok, [Decimal.new("0.67"), Decimal.new("0.66"), Decimal.new("0.67")]}

  """
  @spec spread_decimal(
          Decimal.t(),
          [Decimal.t(), ...],
          non_neg_integer(),
          pos_integer(),
          rounding_mode()
        ) :: {:ok, [Decimal.t(), ...]} | {:error, reason()}
  def spread_decimal(%Decimal{coef: :NaN}, _portions, _digits, _increment, _rounding_mode) do
    {:error, :invalid_arguments}
  end

  def spread_decimal(amount, [_ | _] = portions, digits, increment, rounding_mode) do
    with {:ok, rounded} <- round_decimal(amount, digits, increment, rounding_mode),
         {:ok, lowest} <- lowest_exponent(portions, @maximum_exponent) do
      {total, priors} = prior_sums(scale_portions(portions, lowest))
      spread_total(rounded, total, priors, digits, increment, rounding_mode)
    end
  end

  def spread_decimal(_amount, _portions, _digits, _increment, _rounding_mode) do
    {:error, :invalid_arguments}
  end

  defp spread_total(_rounded, 0, _priors, _digits, _increment, _rounding_mode) do
    {:error, :zero_portions}
  end

  defp spread_total(
         %Decimal{sign: sign, coef: coef},
         total,
         priors,
         digits,
         increment,
         rounding_mode
       ) do
    units = sign * Kernel.div(coef, increment)
    shares = spread_units(priors, units, total, units, rounding_mode, [])
    {:ok, unit_decimals(shares, digits, increment)}
  end

  @doc false
  # The lowest exponent of the portions, or an error when one is not a
  # finite decimal or its exponent is outside -6176 to 6144.
  @spec lowest_exponent([Decimal.t()], integer()) ::
          {:ok, integer()} | {:error, :exponent_out_of_range | :invalid_arguments}
  def lowest_exponent([], lowest) do
    {:ok, lowest}
  end

  def lowest_exponent([%Decimal{sign: sign, coef: coef, exp: exp} | rest], lowest)
      when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
             exp >= @minimum_exponent and exp <= @maximum_exponent do
    lowest_exponent(rest, Kernel.min(exp, lowest))
  end

  def lowest_exponent([%Decimal{sign: sign, coef: coef, exp: exp} | _rest], _lowest)
      when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) do
    {:error, :exponent_out_of_range}
  end

  def lowest_exponent(_portions, _lowest) do
    {:error, :invalid_arguments}
  end

  @doc false
  # Each portion as a signed integer in units of `10 ^ lowest`.
  @spec scale_portions([Decimal.t()], integer()) :: [integer()]
  def scale_portions([%Decimal{sign: sign, coef: coef, exp: exp} | rest], lowest) do
    [sign * coef * Integer.pow(10, exp - lowest) | scale_portions(rest, lowest)]
  end

  def scale_portions(_portions, _lowest) do
    []
  end

  @doc false
  # The sum of the portions, and the sum of the portions before each one
  # but the first, last portion first.
  @spec prior_sums([integer()]) :: {integer(), [integer()]}
  def prior_sums([first | rest]) do
    prior_sums(rest, first, [])
  end

  def prior_sums([]) do
    {0, []}
  end

  @doc false
  @spec prior_sums([integer()], integer(), [integer()]) :: {integer(), [integer()]}
  def prior_sums([], sum, priors) do
    {sum, priors}
  end

  def prior_sums([portion | rest], sum, priors) do
    prior_sums(rest, sum + portion, [sum | priors])
  end

  @doc false
  # The shares in units, first portion first, given the sums before
  # each portion but the first, last portion first. Each share is what
  # remains less the units the portions before it should receive,
  # rounded, and the first portion's share is what remains.
  @spec spread_units([integer()], integer(), integer(), integer(), rounding_mode(), [integer()]) ::
          [integer()]
  def spread_units([], _units, _total, remaining, _rounding_mode, shares) do
    [remaining | shares]
  end

  def spread_units([prior | priors], units, total, remaining, rounding_mode, shares) do
    share = round_ratio(remaining * total - units * prior, total, rounding_mode)
    spread_units(priors, units, total, remaining - share, rounding_mode, [share | shares])
  end

  @doc false
  # `numerator / denominator` rounded to an integer with the mode. The
  # denominator is not zero.
  @spec round_ratio(integer(), integer(), rounding_mode()) :: integer()
  def round_ratio(numerator, denominator, rounding_mode) do
    sign =
      if numerator * denominator < 0 do
        -1
      else
        1
      end

    magnitude = Kernel.abs(numerator)
    divisor = Kernel.abs(denominator)
    quotient = Kernel.div(magnitude, divisor)
    twice = 2 * Kernel.rem(magnitude, divisor)
    sign * (quotient + increments_away(rounding_mode, sign, quotient, twice, divisor))
  end

  @doc false
  # Shares in units as decimals with exponent `-digits`.
  @spec unit_decimals([integer()], non_neg_integer(), pos_integer()) :: [Decimal.t()]
  def unit_decimals([share | shares], digits, increment) when share < 0 do
    [
      %Decimal{sign: -1, coef: -share * increment, exp: -digits}
      | unit_decimals(shares, digits, increment)
    ]
  end

  def unit_decimals([share | shares], digits, increment) do
    [
      %Decimal{sign: 1, coef: share * increment, exp: -digits}
      | unit_decimals(shares, digits, increment)
    ]
  end

  def unit_decimals([], _digits, _increment) do
    []
  end

  @doc false
  # The amount less `parts` shares, in units of the lower of the two
  # exponents, as a multiple of the amount's sign: negative when the
  # shares exceed the amount.
  @spec difference(Decimal.t(), pos_integer(), Decimal.t()) :: integer()
  def difference(%Decimal{coef: coef, exp: exp}, parts, %Decimal{coef: share, exp: share_exp}) do
    lowest = Kernel.min(exp, share_exp)
    coef * Integer.pow(10, exp - lowest) - parts * share * Integer.pow(10, share_exp - lowest)
  end

  @doc false
  # The amount less `parts` shares, at the lower of the two exponents.
  @spec remainder(Decimal.t(), pos_integer(), Decimal.t()) :: Decimal.t()
  def remainder(%Decimal{sign: sign, exp: exp} = amount, parts, %Decimal{exp: share_exp} = share) do
    difference = difference(amount, parts, share)
    lowest = Kernel.min(exp, share_exp)

    cond do
      difference > 0 -> %Decimal{sign: sign, coef: difference, exp: lowest}
      difference < 0 -> %Decimal{sign: -sign, coef: -difference, exp: lowest}
      true -> %Decimal{sign: 1, coef: 0, exp: lowest}
    end
  end

  @doc false
  # The amount divided by the increment, as `{numerator, denominator}`.
  # An amount below a hundredth of an increment matters only by whether
  # it is zero, so a hundredth of an increment stands in for it and `10`
  # is never raised to a huge power.
  @spec scaled_fraction(non_neg_integer(), integer(), pos_integer()) ::
          {non_neg_integer(), pos_integer()}
  def scaled_fraction(coef, shift, increment) when shift >= 0 do
    {coef * Integer.pow(10, shift), increment}
  end

  def scaled_fraction(coef, shift, increment) do
    places = -shift

    if places > 2 and below_power_of_ten?(coef, places - 2) do
      {Kernel.min(coef, 1), 100 * increment}
    else
      {coef, increment * Integer.pow(10, places)}
    end
  end

  @doc false
  # Whether `coef < 10 ^ power`, dividing by ten at most `power` times.
  @spec below_power_of_ten?(non_neg_integer(), non_neg_integer()) :: boolean()
  def below_power_of_ten?(0, _power) do
    true
  end

  def below_power_of_ten?(_coef, 0) do
    false
  end

  def below_power_of_ten?(coef, power) do
    below_power_of_ten?(Kernel.div(coef, 10), power - 1)
  end

  @doc false
  # Whether the mode moves the quotient one increment away from zero,
  # given twice the remainder and the denominator.
  @spec increments_away(rounding_mode(), 1 | -1, integer(), integer(), pos_integer()) :: 0 | 1
  def increments_away(_mode, _sign, _quotient, 0, _denominator) do
    0
  end

  def increments_away(:down, _sign, _quotient, _twice, _denominator) do
    0
  end

  def increments_away(:up, _sign, _quotient, _twice, _denominator) do
    1
  end

  def increments_away(:ceiling, sign, _quotient, _twice, _denominator) do
    if sign == 1 do
      1
    else
      0
    end
  end

  def increments_away(:floor, sign, _quotient, _twice, _denominator) do
    if sign == -1 do
      1
    else
      0
    end
  end

  def increments_away(mode, _sign, quotient, twice, denominator) do
    cond do
      twice > denominator -> 1
      twice < denominator -> 0
      true -> tie_away(mode, quotient)
    end
  end

  @doc false
  # Whether a tie moves the quotient away from zero.
  @spec tie_away(:half_up | :half_down | :half_even, integer()) :: integer()
  def tie_away(:half_up, _quotient) do
    1
  end

  def tie_away(:half_down, _quotient) do
    0
  end

  def tie_away(:half_even, quotient) do
    rem(quotient, 2)
  end

  @doc false
  # The digits, the increment and the rounding mode to round with, from
  # a currency and the `:currency_digits` and `:rounding_mode` options.
  # Any term is accepted for either argument: what cannot be used is an
  # error, never an exception.
  @spec rounding_terms(term(), term()) ::
          {:ok, {non_neg_integer(), pos_integer(), rounding_mode()}} | {:error, reason()}
  def rounding_terms(currency, options) do
    choice = option(options, :currency_digits, :iso)

    with {:ok, digits} <- currency_digits(currency, choice),
         {:ok, increment} <- currency_increment(currency, choice) do
      rounding_mode = option(options, :rounding_mode, @default_rounding_mode)

      if rounding_mode in @rounding_modes do
        {:ok, {digits, increment, rounding_mode}}
      else
        {:error, {:invalid_rounding_mode, rounding_mode}}
      end
    end
  end

  @doc false
  # The value of the first `key` in a keyword list, or `default`. Unlike
  # `Keyword.get/3` it accepts any term, and anything that is not a
  # keyword entry is skipped.
  @spec option(term(), atom(), term()) :: term()
  def option([{key, value} | _rest], key, _default) do
    value
  end

  def option([_entry | rest], key, default) do
    option(rest, key, default)
  end

  def option(_options, _key, default) do
    default
  end

  @doc false
  # The digits that a `:currency_digits` choice selects for a currency:
  # `:iso` (or `nil`, the default) the ISO 4217 digits, falling back to
  # the currency's digits where ISO defines none, `:accounting` the
  # currency's digits, `:cash` its cash digits, or an integer from `0` to
  # `6143`. A currency's own digits are checked the same way.
  @spec currency_digits(term(), term()) :: {:ok, non_neg_integer()} | {:error, reason()}
  def currency_digits(%Localize.Currency{iso_digits: nil, digits: digits}, choice)
      when choice in [:iso, nil] do
    checked_digits(digits)
  end

  def currency_digits(%Localize.Currency{iso_digits: digits}, choice) when choice in [:iso, nil] do
    checked_digits(digits)
  end

  def currency_digits(%Localize.Currency{digits: digits}, :accounting) do
    checked_digits(digits)
  end

  def currency_digits(%Localize.Currency{cash_digits: digits}, :cash) do
    checked_digits(digits)
  end

  def currency_digits(%Localize.Currency{}, choice) do
    chosen_digits(choice)
  end

  def currency_digits(currency, _choice) do
    {:error, {:invalid_currency, currency}}
  end

  defp checked_digits(digits)
       when is_integer(digits) and digits >= 0 and digits <= @maximum_digits do
    {:ok, digits}
  end

  defp checked_digits(digits) do
    {:error, {:invalid_currency_digits, digits}}
  end

  defp chosen_digits(digits)
       when is_integer(digits) and digits >= 0 and digits <= @maximum_digits do
    {:ok, digits}
  end

  defp chosen_digits(choice) do
    {:error, {:invalid_digits, choice}}
  end

  @doc false
  # The increment a currency rounds to, in units of its last digit: its
  # cash rounding for `:cash` and its rounding otherwise. A currency
  # defined with `Money.Currency.new/2` and no `:cash_round_nearest` or
  # `:round_nearest` has a `nil` increment, and one with neither has `0`:
  # both round to the last digit.
  @spec currency_increment(term(), term()) :: {:ok, pos_integer()} | {:error, reason()}
  def currency_increment(%Localize.Currency{cash_rounding: increment}, :cash) do
    checked_increment(increment)
  end

  def currency_increment(%Localize.Currency{rounding: increment}, _choice) do
    checked_increment(increment)
  end

  def currency_increment(currency, _choice) do
    {:error, {:invalid_currency, currency}}
  end

  defp checked_increment(increment) when increment in [0, nil] do
    {:ok, 1}
  end

  defp checked_increment(increment) when is_integer(increment) and increment > 0 do
    {:ok, increment}
  end

  defp checked_increment(increment) do
    {:error, {:invalid_increment, increment}}
  end

  @doc false
  # Whether a currency has the shape `rounding_terms/2` relies on: digits,
  # cash digits and ISO digits (which may be `nil`) from `0` to `6143`,
  # and a rounding and a cash rounding that are `nil` or a non-negative
  # integer. Every CLDR currency has it.
  @spec currency_shaped?(term()) :: boolean()
  def currency_shaped?(%Localize.Currency{
        digits: digits,
        cash_digits: cash_digits,
        iso_digits: iso_digits,
        rounding: rounding,
        cash_rounding: cash_rounding
      }) do
    digits?(digits) and digits?(cash_digits) and (is_nil(iso_digits) or digits?(iso_digits)) and
      increment?(rounding) and increment?(cash_rounding)
  end

  def currency_shaped?(_currency) do
    false
  end

  defp digits?(digits) do
    is_integer(digits) and digits >= 0 and digits <= @maximum_digits
  end

  defp increment?(increment) do
    is_nil(increment) or (is_integer(increment) and increment >= 0)
  end
end
