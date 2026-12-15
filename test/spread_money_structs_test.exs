defmodule MoneySpreadMoneyStructsTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  property "spread/2 works with Money.t() portions" do
    check all(
            portions <- list_of(integer(1..1000), min_length: 1, max_length: 100),
            spread_pennies <- positive_integer(),
            max_runs: 1_000
          ) do
      code = :usd
      amount = Money.from_integer(spread_pennies, code)
      portions = Enum.map(portions, &Money.from_integer(&1, code))

      splits = Money.spread(amount, portions)

      {:ok, sum} = Money.sum(splits)
      assert Money.equal?(sum, amount)
    end
  end

  test "Money.spread/3 returns an error for money portions that sum to zero" do
    for portions <- [[Money.new(:USD, 0)], [Money.new(:USD, 1), Money.new(:USD, -1)]] do
      assert {:error, {ArgumentError, "Cannot spread money across portions that sum to zero"}} =
               Money.spread(Money.new(:USD, 10), portions)
    end
  end

  test "Money.spread/3 returns an error for money portions that are not all monies of one currency" do
    for portions <- [
          [Money.new(:USD, 1), Money.new(:EUR, 1)],
          [Money.new(:USD, 1), 1],
          [Money.new(:USD, 1), "a"]
        ] do
      assert {:error, {ArgumentError, "Portions must all be numbers or all be monies " <> _}} =
               Money.spread(Money.new(:USD, 10), portions)
    end
  end

  test "Money.spread/3 spreads across money portions in another currency" do
    shares = Money.spread(Money.new(:USD, 10), [Money.new(:EUR, 2), Money.new(:EUR, 1)])
    assert shares == [Money.new(:USD, "6.67"), Money.new(:USD, "3.33")]
  end
end
