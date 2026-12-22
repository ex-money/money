defmodule Money.ProrationTest do
  use ExUnit.Case, async: true

  alias Money.Proration

  doctest Money.Proration

  @modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  @plan_days [1, 7, 28, 30, 31, 90, 365]

  @prices [
    Decimal.new(0),
    Decimal.new("0.01"),
    Decimal.new(10),
    Decimal.new(35),
    Decimal.new("35.00"),
    Decimal.new("99.95"),
    Decimal.new("-12.5"),
    Decimal.new(1, 3, 2),
    Decimal.new(1, 12_345_678_901_234_567_890_123_456_789_012_345_678, -3)
  ]

  @invalid_decimals [
    nil,
    35,
    "35",
    Decimal.new("NaN"),
    Decimal.new("Infinity"),
    %Decimal{sign: 1, coef: 1, exp: 6145},
    %Decimal{sign: 1, coef: 1, exp: -6177}
  ]

  describe "credit/6" do
    test "is the exact value rounded once, for every price, day and mode" do
      for price <- @prices,
          plan_days <- @plan_days,
          remaining <- days(plan_days),
          {digits, increment} <- [{0, 1}, {2, 1}, {2, 5}, {3, 1}],
          mode <- @modes do
        # price * remaining / plan_days in units of increment * 10^-digits
        {numerator, denominator} = fraction(price)
        numerator = numerator * remaining * Integer.pow(10, digits)
        denominator = denominator * plan_days * increment
        units = round_fraction(numerator, denominator, mode) * increment

        assert {:ok, credit} =
                 Proration.credit(price, remaining, plan_days, digits, increment, mode)

        assert credit.exp == -digits

        assert credit.sign * credit.coef == units,
               "#{price} * #{remaining} / #{plan_days} #{mode} gave #{credit}"
      end
    end

    test "lies between zero and the rounded price while the interval lasts" do
      for price <- @prices,
          price.sign == 1,
          plan_days <- @plan_days,
          remaining <- 0..plan_days//1,
          mode <- @modes do
        {:ok, credit} = Proration.credit(price, remaining, plan_days, 2, 1, mode)
        {:ok, full} = Money.Rounding.round_decimal(price, 2, 1, mode)

        refute Decimal.negative?(credit)
        assert {:ok, order} = Money.Arithmetic.compare(credit, full)
        assert order in [:lt, :eq]
      end
    end

    test "does not follow the caller's Decimal context" do
      Decimal.Context.with(%Decimal.Context{precision: 2}, fn ->
        assert Proration.credit(Decimal.new(35), 3, 30, 2, 1, :up) == {:ok, Decimal.new("3.50")}
      end)
    end

    test "refuses arguments outside their ranges" do
      for price <- @invalid_decimals do
        assert Proration.credit(price, 3, 30, 2, 1, :up) == {:error, :invalid_arguments}
      end

      price = Decimal.new(35)

      for arguments <- [
            [price, 3.0, 30, 2, 1, :up],
            [price, nil, 30, 2, 1, :up],
            [price, 3, 0, 2, 1, :up],
            [price, 3, -30, 2, 1, :up],
            [price, 3, nil, 2, 1, :up],
            [price, 3, 30, -1, 1, :up],
            [price, 3, 30, 2, 0, :up],
            [price, 3, 30, 2, 1, :bogus]
          ] do
        assert apply(Proration, :credit, arguments) == {:error, :invalid_arguments}
      end
    end
  end

  describe "credit_days/6" do
    test "is the exact number of days rounded once, for every pair of prices and mode" do
      for price <- @prices,
          new_price <- @prices,
          new_price.coef != 0,
          plan_days <- [1, 28, 31, 90],
          new_plan_days <- [1, 30, 365],
          remaining <- days(plan_days),
          mode <- @modes do
        {numerator, denominator} = fraction(price)
        {new_numerator, new_denominator} = fraction(new_price)
        value = numerator * remaining * new_plan_days * new_denominator
        cost = denominator * plan_days * new_numerator

        assert Proration.credit_days(price, remaining, plan_days, new_price, new_plan_days, mode) ==
                 {:ok, round_fraction(value, cost, mode)}
      end
    end

    test "gives back the days remaining for a plan of the same price and length" do
      for price <- @prices,
          price.coef != 0,
          plan_days <- @plan_days,
          remaining <- days(plan_days),
          mode <- @modes do
        assert Proration.credit_days(price, remaining, plan_days, price, plan_days, mode) ==
                 {:ok, remaining}
      end
    end

    test "refuses to turn a value into days of a free plan" do
      free = Decimal.new("0.00")
      price = Decimal.new(35)

      assert Proration.credit_days(price, 3, 30, free, 30, :up) == {:error, :zero_price}
      assert Proration.credit_days(price, 0, 30, free, 30, :up) == {:ok, 0}
      assert Proration.credit_days(free, 3, 30, free, 30, :up) == {:ok, 0}
    end

    test "refuses arguments outside their ranges" do
      price = Decimal.new(35)

      for invalid <- @invalid_decimals do
        assert Proration.credit_days(invalid, 3, 30, price, 30, :up) ==
                 {:error, :invalid_arguments}

        assert Proration.credit_days(price, 3, 30, invalid, 30, :up) ==
                 {:error, :invalid_arguments}
      end

      for arguments <- [
            [price, 3.0, 30, price, 30, :up],
            [price, 3, 0, price, 30, :up],
            [price, 3, 30, price, 0, :up],
            [price, 3, 30, price, nil, :up],
            [price, 3, 30, price, 30, :bogus]
          ] do
        assert apply(Proration, :credit_days, arguments) == {:error, :invalid_arguments}
      end
    end
  end

  # Before the end of the interval, at it and after it.
  defp days(plan_days) do
    Enum.uniq([-40, -1, 0, 1, div(plan_days, 3), div(plan_days, 2), plan_days - 1, plan_days])
  end

  defp fraction(%Decimal{sign: sign, coef: coef, exp: exp}) when exp >= 0 do
    {sign * coef * Integer.pow(10, exp), 1}
  end

  defp fraction(%Decimal{sign: sign, coef: coef, exp: exp}) do
    {sign * coef, Integer.pow(10, -exp)}
  end

  # The integer a mode chooses for a fraction, from its floor, where the
  # code under test works with magnitudes and a sign.
  defp round_fraction(numerator, denominator, mode) when denominator < 0 do
    round_fraction(-numerator, -denominator, mode)
  end

  defp round_fraction(numerator, denominator, mode) do
    floor = Integer.floor_div(numerator, denominator)

    case Integer.mod(numerator, denominator) do
      0 -> floor
      rest -> neighbour(mode, floor, numerator > 0, 2 * rest - denominator)
    end
  end

  defp neighbour(:floor, floor, _positive?, _past_half) do
    floor
  end

  defp neighbour(:ceiling, floor, _positive?, _past_half) do
    floor + 1
  end

  defp neighbour(:down, floor, positive?, _past_half) do
    if positive? do
      floor
    else
      floor + 1
    end
  end

  defp neighbour(:up, floor, positive?, _past_half) do
    if positive? do
      floor + 1
    else
      floor
    end
  end

  defp neighbour(_half, floor, _positive?, past_half) when past_half > 0 do
    floor + 1
  end

  defp neighbour(_half, floor, _positive?, past_half) when past_half < 0 do
    floor
  end

  defp neighbour(:half_up, floor, positive?, 0) do
    neighbour(:up, floor, positive?, 0)
  end

  defp neighbour(:half_down, floor, positive?, 0) do
    neighbour(:down, floor, positive?, 0)
  end

  defp neighbour(:half_even, floor, _positive?, 0) do
    floor + Integer.mod(floor, 2)
  end
end
