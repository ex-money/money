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

  # Amounts one last digit below `k * parts` cents, with coefficients of
  # 30 to 42 digits: the quotient is just below a cent boundary, which a
  # quotient rounded to 34 digits crossed, leaving a remainder of the
  # other sign. Checked with integers, since Decimal's default context
  # would round the sums.
  test "Money.split/3 conserves and bounds the remainder for amounts of any width" do
    failures =
      for digits <- 30..42,
          parts <- [3, 7, 9, 30, 97, 300, 999, 7001],
          k <- [1, 2, 7],
          sign <- [1, -1],
          mode <- Money.RoundingOracle.modes(),
          exp = -(digits - 1),
          coef = k * parts * Integer.pow(10, -2 - exp) - 1,
          money = %Money{currency: :USD, amount: Decimal.new(sign, coef, exp)},
          {share, remainder} = Money.split(money, parts, rounding_mode: mode),
          not exact_split?(money.amount, parts, share.amount, remainder.amount) do
        {Decimal.to_string(money.amount), parts, mode, Decimal.to_string(share.amount),
         Decimal.to_string(remainder.amount)}
      end

    assert failures == []
  end

  test "Money.split/3 returns an error for what is not a money" do
    assert Money.split(1, 3) == {:error, {Money.Invalid, "Cannot split 1"}}
  end

  test "Money.split/3 truncates the share whatever the rounding mode" do
    for mode <- Money.RoundingOracle.modes() do
      assert Money.split(Money.new(:USD, 200), 3, rounding_mode: mode) ==
               {Money.new(:USD, "66.66"), Money.new(:USD, "0.02")}

      assert Money.split(Money.new(:USD, "-200"), 3, rounding_mode: mode) ==
               {Money.new(:USD, "-66.66"), Money.new(:USD, "-0.02")}

      assert Money.split(Money.new(:USD, "1.99"), 2, rounding_mode: mode) ==
               {Money.new(:USD, "0.99"), Money.new(:USD, "0.01")}
    end

    assert Money.split(Money.new(:USD, 200), 3, rounding_mode: :bogus) ==
             {:error, {ArgumentError, "Invalid :rounding_mode. Found :bogus"}}
  end

  test "Money.split/3 rounds the exact quotient of a long amount" do
    money = %Money{
      currency: :USD,
      amount: Decimal.new(1, 14_001_999_999_999_999_999_999_999_999_999_999, -32)
    }

    assert {%Money{amount: share}, %Money{amount: remainder}} = Money.split(money, 7001)
    assert share == Decimal.new("0.01")
    assert remainder == Decimal.new(1, 7_000_999_999_999_999_999_999_999_999_999_999, -32)
  end

  test "Money.split/3 returns an error for an exponent outside Decimal's range" do
    assert {:error, {Money.InvalidAmountError, "Cannot round an amount with exponent 7000." <> _}} =
             Money.split(%Money{currency: :USD, amount: Decimal.new(1, 5, 7000)}, 3)

    assert {:error,
            {Money.InvalidAmountError,
             "Cannot round an amount with exponent -7000. The smallest exponent is -6176"}} =
             Money.split(%Money{currency: :USD, amount: Decimal.new(1, 5, -7000)}, 3)
  end

  test "Money.split/3 returns a NaN money as both share and remainder" do
    nan = %Money{currency: :USD, amount: Decimal.new("NaN")}
    assert {%Money{amount: share}, %Money{amount: remainder}} = Money.split(nan, 3)
    assert Decimal.nan?(share) and Decimal.nan?(remainder)
  end

  # `parts` shares and the remainder add up to the amount, the share is a
  # whole number of cents, and the remainder has the amount's sign and is
  # less than one cent for each part, all compared as integers at the
  # lowest exponent.
  defp exact_split?(amount, parts, share, remainder) do
    lowest = Enum.min([amount.exp, share.exp, remainder.exp])
    total = parts * signed(share, lowest) + signed(remainder, lowest)
    left = signed(remainder, lowest) * amount.sign
    bound = parts * Integer.pow(10, -2 - lowest)

    total == signed(amount, lowest) and share.exp == -2 and share.sign == amount.sign and
      left >= 0 and left < bound
  end

  defp signed(%Decimal{sign: sign, coef: coef, exp: exp}, lowest) do
    sign * coef * Integer.pow(10, exp - lowest)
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
