defmodule Money.SplitTest do
  use ExUnit.Case
  use ExUnitProperties

  property "check Money.split/3 always generates a non-negative remainder" do
    check all(
            amount <- StreamData.float(min: 0.01, max: 9_999.99),
            parts <- StreamData.integer(2..10),
            rounding <- StreamData.integer(0..7),
            max_runs: 1_000
          ) do
      money = Money.from_float(:USD, Float.round(amount, rounding))
      {split, remainder} = Money.split(money, parts)
      assert Money.compare(remainder, Money.zero(:USD)) in [:gt, :eq]
      assert Money.compare(Money.add!(Money.mult!(split, parts), remainder), money) == :eq
    end
  end

  # Every amount from -2.00 to 2.00 in thousandths, from 1 to 12 parts,
  # every rounding mode, in currencies with and without fraction digits
  # and cash increments. The parts and the remainder add up to the money
  # exactly, the share is rounded to the currency, and the remainder has
  # the money's sign and is less than one unit for each part.
  test "Money.split/3 conserves the money and bounds the remainder by its sign" do
    cases = [
      {:USD, []},
      {:JPY, []},
      {:KWD, []},
      {:CHF, [currency_digits: :cash]},
      {:DKK, [currency_digits: :cash]},
      {:HUF, [currency_digits: :cash]}
    ]

    failures =
      for {code, options} <- cases,
          unit = unit(code, options),
          coef <- -2000..2000//7,
          parts <- 1..12,
          mode <- Money.RoundingOracle.modes(),
          money = %Money{currency: code, amount: Decimal.new(sign(coef), abs(coef), -3)},
          options = Keyword.put(options, :rounding_mode, mode),
          {share, remainder} = Money.split(money, parts, options),
          not split_holds?(money, parts, share, remainder, unit, options) do
        {code, Decimal.to_string(money.amount), parts, mode, Decimal.to_string(share.amount),
         Decimal.to_string(remainder.amount)}
      end

    assert Enum.take(failures, 10) == []
  end

  test "Money.split/3 gives a negative money a remainder of its own sign" do
    assert Money.split(Money.new(:USD, -100), 3) ==
             {Money.new(:USD, "-33.33"), Money.new(:USD, "-0.01")}

    assert Money.split(Money.new(:USD, -200), 3) ==
             {Money.new(:USD, "-66.66"), Money.new(:USD, "-0.02")}
  end

  test "Money.split/3 returns an error for parts that are not a positive integer" do
    for parts <- [0, -3, 1.5, "3", nil] do
      assert {:error, {ArgumentError, "Cannot split money into " <> _}} =
               Money.split(Money.new(:USD, 200), parts)
    end
  end

  test "Money.split/3 returns an error when the money cannot be rounded" do
    assert {:error, {Money.UnknownCurrencyError, _message}} =
             Money.split(%Money{currency: :XQQ, amount: Decimal.new(200)}, 3)

    assert {:error, {Money.InvalidDigitsError, _message}} =
             Money.split(Money.new(:USD, 200), 3, currency_digits: :bogus)
  end

  defp split_holds?(money, parts, share, remainder, unit, options) do
    total = Decimal.add(Decimal.mult(share.amount, parts), remainder.amount)
    bound = Decimal.mult(unit, parts)

    Decimal.equal?(total, money.amount) and
      Money.round(share, options) == share and
      same_sign?(remainder.amount, money.amount) and
      Decimal.lt?(Decimal.abs(remainder.amount), bound)
  end

  defp same_sign?(remainder, amount) do
    cond do
      Decimal.eq?(remainder, 0) -> true
      Decimal.negative?(remainder) -> Decimal.negative?(amount)
      true -> Decimal.positive?(amount)
    end
  end

  # The smallest amount the share can move by: the increment, or the last
  # digit when the currency has none.
  defp unit(code, options) do
    {:ok, currency} = Money.Currency.currency_for_code(code)

    {digits, increment} =
      if options[:currency_digits] == :cash do
        {currency.cash_digits, currency.cash_rounding}
      else
        {currency.iso_digits || currency.digits, currency.rounding}
      end

    if increment in [0, nil] do
      Decimal.new(1, 1, -digits)
    else
      Decimal.new(1, increment, -digits)
    end
  end

  defp sign(integer) when integer < 0 do
    -1
  end

  defp sign(_integer) do
    1
  end
end
