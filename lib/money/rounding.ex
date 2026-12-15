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

  @rounding_modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  @typedoc "A rounding mode, as in `Decimal.Context`."
  @type rounding_mode :: :down | :half_up | :half_even | :ceiling | :floor | :half_down | :up

  @typedoc "The reason `round_decimal/4` returns an error."
  @type reason :: :infinite_amount | :exponent_out_of_range | :invalid_arguments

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
end
