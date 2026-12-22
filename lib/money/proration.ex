defmodule Money.Proration do
  @moduledoc """
  Prorates the price of a plan by days, with integers alone.

  `credit/6` is the value of the days left in a plan's interval and
  `credit_days/6` the number of days of another plan that value funds.
  They are the arithmetic behind `Money.Subscription.change_plan/3`,
  which counts the days and turns this module's errors into messages.

  Each result is rounded once, from its exact value: a price is never
  divided into a rounded price per day, the days are not computed from
  the rounded credit, and the caller's `Decimal.Context` plays no part.

  """

  # The exponents that `Money.Arithmetic` accepts, so that `10` is never
  # raised to a huge power.
  @minimum_exponent -6176
  @maximum_exponent 6144

  @rounding_modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  defguardp is_finite_amount(sign, coef, exp)
            when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) and
                   exp >= @minimum_exponent and exp <= @maximum_exponent

  defguardp is_days(days) when is_integer(days) and days > 0

  @doc """
  Returns the part of a price that pays for the days remaining in an
  interval.

  ### Arguments

  * `price` is a finite `t:Decimal.t/0`, the price of the interval.

  * `days_remaining` is the integer number of days left in the interval.
    It is negative when the interval has ended.

  * `plan_days` is the number of days in the interval, a positive
    integer.

  * `digits`, `increment` and `rounding_mode` are as for
    `Money.Rounding.round_decimal/4`.

  ### Returns

  * `{:ok, credit}` where `credit` is `price * days_remaining / plan_days`
    rounded once, or

  * `{:error, :invalid_arguments}`.

  ### Example

      iex> Money.Proration.credit(Decimal.new(35), 3, 30, 2, 1, :up)
      {:ok, Decimal.new("3.50")}

  """
  @spec credit(
          Decimal.t(),
          integer(),
          pos_integer(),
          non_neg_integer(),
          pos_integer(),
          Money.Rounding.rounding_mode()
        ) :: {:ok, Decimal.t()} | {:error, Money.Rounding.reason()}
  def credit(
        %Decimal{sign: sign, coef: coef, exp: exp},
        days_remaining,
        plan_days,
        digits,
        increment,
        rounding_mode
      )
      when is_finite_amount(sign, coef, exp) and is_integer(days_remaining) do
    value = sign * coef * days_remaining

    # `round_quotient/5` refuses the other arguments outside their ranges.
    Money.Rounding.round_quotient(
      %Decimal{sign: sign_of(value), coef: Kernel.abs(value), exp: exp},
      plan_days,
      digits,
      increment,
      rounding_mode
    )
  end

  def credit(_price, _days_remaining, _plan_days, _digits, _increment, _rounding_mode) do
    {:error, :invalid_arguments}
  end

  @doc """
  Returns the number of days of a new plan that the days remaining in
  the current plan's interval pay for.

  ### Arguments

  * `price` is a finite `t:Decimal.t/0`, the price of the current
    interval.

  * `days_remaining` is the integer number of days left in the current
    interval. It is negative when the interval has ended.

  * `plan_days` is the number of days in the current interval, a positive
    integer.

  * `new_price` is a finite `t:Decimal.t/0`, the price of the new plan's
    interval.

  * `new_plan_days` is the number of days in the new plan's interval, a
    positive integer.

  * `rounding_mode` is as for `Money.Rounding.round_decimal/4`.

  ### Returns

  * `{:ok, days}` where `days` is the exact value of the days remaining
    divided by the new plan's exact price per day, rounded once to an
    integer. It is `0` when the days remaining are worth nothing, or

  * `{:error, :zero_price}` if the new plan is free and the days
    remaining have a value, since no number of days uses it up, or

  * `{:error, :invalid_arguments}`.

  ### Examples

      iex> Money.Proration.credit_days(Decimal.new(35), 3, 30, Decimal.new(35), 30, :up)
      {:ok, 3}

      iex> Money.Proration.credit_days(Decimal.new(35), 3, 30, Decimal.new(0), 30, :up)
      {:error, :zero_price}

  """
  @spec credit_days(
          Decimal.t(),
          integer(),
          pos_integer(),
          Decimal.t(),
          pos_integer(),
          Money.Rounding.rounding_mode()
        ) :: {:ok, integer()} | {:error, :invalid_arguments | :zero_price}
  def credit_days(
        %Decimal{sign: sign, coef: coef, exp: exp},
        days_remaining,
        plan_days,
        %Decimal{sign: new_sign, coef: new_coef, exp: new_exp},
        new_plan_days,
        rounding_mode
      )
      when is_finite_amount(sign, coef, exp) and is_finite_amount(new_sign, new_coef, new_exp) and
             is_integer(days_remaining) and is_days(plan_days) and is_days(new_plan_days) and
             rounding_mode in @rounding_modes do
    # (price * days_remaining / plan_days) / (new_price / new_plan_days),
    # with both prices at the lower of their exponents.
    value = sign * coef * days_remaining * new_plan_days * scale(exp, new_exp)
    cost = new_sign * new_coef * plan_days * scale(new_exp, exp)
    days_funded(value, cost, rounding_mode)
  end

  def credit_days(
        _price,
        _days_remaining,
        _plan_days,
        _new_price,
        _new_plan_days,
        _rounding_mode
      ) do
    {:error, :invalid_arguments}
  end

  defp days_funded(0, _cost, _rounding_mode) do
    {:ok, 0}
  end

  defp days_funded(_value, 0, _rounding_mode) do
    {:error, :zero_price}
  end

  defp days_funded(value, cost, rounding_mode) do
    {:ok, Money.Rounding.round_ratio(value, cost, rounding_mode)}
  end

  # The power of ten that takes a coefficient at `exp` to the lower of
  # `exp` and `other`.
  defp scale(exp, other) when exp > other do
    Integer.pow(10, exp - other)
  end

  defp scale(_exp, _other) do
    1
  end

  defp sign_of(value) when value < 0 do
    -1
  end

  defp sign_of(_value) do
    1
  end
end
