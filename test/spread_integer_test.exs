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
end
