defmodule MoneySpreadNumbersTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  property "spread/2 works with number portions" do
    # Max length is small; apparently float generation in stream_data is notably slow.

    check all(
            portions <-
              list_of(one_of([float(min: 0.001, max: 1.0e16), positive_integer()]),
                min_length: 1,
                max_length: 10
              ),
            spread_pennies <- positive_integer(),
            max_runs: 1_000
          ) do
      amount = Money.from_integer(spread_pennies, :usd)
      splits = Money.spread(amount, portions)

      {:ok, sum} = Money.sum(splits)
      assert Money.equal?(sum, amount)
    end
  end

  test "Money.spread/3 returns an error for no portions" do
    assert {:error, {ArgumentError, "Cannot spread money across []"}} =
             Money.spread(Money.new(:USD, 10), [])
  end

  test "Money.spread/3 returns an error for portions that sum to zero" do
    for portions <- [[0], [0, 0], [0.0, -0.0], [1, -1], [2.5, -1, -1.5]] do
      assert {:error, {ArgumentError, "Cannot spread money across portions that sum to zero"}} =
               Money.spread(Money.new(:USD, 10), portions)
    end
  end

  test "Money.spread/3 accepts negative portions that do not sum to zero" do
    shares = Money.spread(Money.new(:USD, 10), [3, -1])
    assert Money.equal?(Money.sum!(shares), Money.new(:USD, 10))
  end

  test "Money.spread/3 returns an error for portions that are not numbers" do
    for portions <- [["a", "b"], [1, "b"], [1, nil], [Decimal.new(1)], [1, Money.new(:USD, 1)]] do
      assert {:error, {ArgumentError, "Portions must all be numbers or all be monies " <> _}} =
               Money.spread(Money.new(:USD, 10), portions)
    end
  end
end
