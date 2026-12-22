defmodule MoneySpreadIntegerTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  property "spread/2 works with a single integer as number of portions" do
    check all(
            portions <- integer(1..300),
            spread_pennies <- positive_integer(),
            max_runs: 1_000
          ) do
      amount = Money.from_integer(spread_pennies, :usd)
      splits = Money.spread(amount, portions)

      {:ok, sum} = Money.sum(splits)
      assert Money.equal?(sum, amount)
    end
  end

  # The errors apply to every kind of portions, not only an integer.
  @portions [3, [2, 1], [Money.new(:USD, 2), Money.new(:USD, 1)]]

  test "Money.spread/3 returns the error Money.round/2 gives for invalid options" do
    money = Money.new(:USD, 10)

    for portions <- @portions do
      assert {:error, {ArgumentError, "Invalid :rounding_mode. Found :sideways"}} =
               Money.spread(money, portions, rounding_mode: :sideways)

      assert {:error, {Money.InvalidDigitsError, _message}} =
               Money.spread(money, portions, currency_digits: :bogus)

      assert {:error, {ArgumentError, "Invalid options. Found :bogus"}} =
               Money.spread(money, portions, :bogus)
    end
  end

  test "Money.spread/3 does not depend on the caller's Decimal context" do
    task =
      Task.async(fn ->
        Decimal.Context.set(%Decimal.Context{precision: 3, traps: [:rounded, :inexact]})

        for portions <- @portions do
          Money.spread(Money.new(:USD, "1234"), portions)
        end
      end)

    expected =
      for portions <- @portions do
        Money.spread(Money.new(:USD, "1234"), portions)
      end

    assert Task.await(task) == expected
  end

  test "Money.spread/3 returns the error for an amount that cannot be rounded" do
    for portions <- @portions do
      assert {:error, {Money.UnknownCurrencyError, _message}} =
               Money.spread(%Money{currency: :XQQ, amount: Decimal.new(1)}, portions)

      assert {:error, {Money.InvalidAmountError, "Cannot round an infinite amount"}} =
               Money.spread(%Money{currency: :USD, amount: Decimal.new("Infinity")}, portions)
    end
  end

  test "Money.spread/3 returns an error for a count of portions below one" do
    for portions <- [0, -1, -100] do
      assert {:error, {ArgumentError, "Cannot spread money across " <> _}} =
               Money.spread(Money.new(:USD, 10), portions)
    end
  end

  test "Money.spread/3 rounds the amount with the options, so cash shares add up to it" do
    assert Money.spread(Money.new(:DKK, "1.01"), 2, currency_digits: :cash) ==
             [Money.new(:DKK, "0.50"), Money.new(:DKK, "0.50")]

    assert Money.spread(Money.new(:DKK, "1.30"), 3, currency_digits: :cash) ==
             [Money.new(:DKK, "0.50"), Money.new(:DKK, "0.50"), Money.new(:DKK, "0.50")]

    assert Money.spread(Money.new(:USD, "1.005"), 2, rounding_mode: :up) ==
             [Money.new(:USD, "0.50"), Money.new(:USD, "0.51")]
  end

  property "Money.spread/3 spreads an amount of any width evenly across equal portions" do
    check all(
            digits <- integer(1..60),
            units <- integer(1..1_000_000),
            portions <- integer(1..50),
            max_runs: 500
          ) do
      amount = Money.new(:USD, Decimal.new(1, units * Integer.pow(10, digits), -2))
      shares = Money.spread(amount, portions)

      coefficients = Enum.map(shares, fn %Money{amount: %Decimal{coef: coef, exp: -2}} -> coef end)

      assert length(shares) == portions
      assert Enum.max(coefficients) - Enum.min(coefficients) <= 1
      assert Enum.sum(coefficients) == units * Integer.pow(10, digits)
    end
  end

  test "Money.spread/3 reads float portions as their shortest decimals" do
    assert Money.spread(Money.new(:USD, 1), [0.1, 0.2, 0.7]) ==
             [Money.new(:USD, "0.10"), Money.new(:USD, "0.20"), Money.new(:USD, "0.70")]

    assert Money.spread(Money.new(:USD, "1E30"), [0.5, 0.5]) ==
             [
               Money.new(:USD, "500000000000000000000000000000.00"),
               Money.new(:USD, "500000000000000000000000000000.00")
             ]
  end

  @tag :digital_token
  test "Money.spread/3 spreads a digital token to 34 digits, with no remainder" do
    token = Money.new("Q9PB7XDNF", 10)
    shares = Money.spread(token, 3)

    assert Enum.map(shares, &Decimal.to_string(&1.amount)) == [
             "3.333333333333333333333333333333333",
             "3.333333333333333333333333333333334",
             "3.333333333333333333333333333333333"
           ]

    assert {:error, {ArgumentError, "Cannot spread money across portions that sum to zero"}} =
             Money.spread(token, [1, -1])
  end

  test "Money.spread/3 returns an error for portions that are not finite or out of range" do
    money = Money.new(:USD, 10)
    infinite = %Money{currency: :USD, amount: Decimal.new("Infinity")}
    tiny = %Money{currency: :USD, amount: Decimal.new(1, 1, -6177)}

    assert {:error, {ArgumentError, "Cannot spread " <> _}} =
             Money.spread(money, [Money.new(:USD, 1), infinite])

    assert {:error, {ArgumentError, "Cannot spread money across " <> message}} =
             Money.spread(money, [Money.new(:USD, 1), tiny])

    assert message =~ "an exponent is outside the range -6176 to 6144"
  end
end
