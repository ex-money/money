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

  # Portions in the same proportion have the same shares, so decimals are
  # checked against integers and against monies of the same amounts.
  property "Money.spread/3 spreads across decimals as across numbers and monies in proportion" do
    check all(
            integers <- list_of(integer(-1_000..1_000_000), min_length: 1, max_length: 10),
            Enum.sum(integers) != 0,
            places <- integer(0..40),
            cents <- integer(-1_000_000..1_000_000),
            mode <- member_of([:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]),
            max_runs: 500
          ) do
      amount = Money.from_integer(cents, :USD)
      options = [rounding_mode: mode]
      decimals = Enum.map(integers, &%Decimal{sign: sign(&1), coef: abs(&1), exp: -places})
      monies = Enum.map(decimals, &%Money{currency: :EUR, amount: &1})
      shares = Money.spread(amount, decimals, options)

      assert shares == Money.spread(amount, integers, options)
      assert shares == Money.spread(amount, monies, options)
      assert Money.equal?(Money.sum!(shares), amount)
    end
  end

  test "Money.spread/3 mixes decimals with integers and floats" do
    expected = Money.spread(Money.new(:USD, "2.50"), [2.5, 1, 1])

    for portions <- [
          [Decimal.new("2.5"), Decimal.new(1), Decimal.new(1)],
          [Decimal.new("2.50"), 1, 1.0],
          [2.5, Decimal.new("1.000"), 1]
        ] do
      assert Money.spread(Money.new(:USD, "2.50"), portions) == expected
    end
  end

  test "Money.spread/3 keeps every digit of a decimal portion" do
    # The two differ only in their 40th digit, which a float or the
    # caller's context would lose.
    wide = %Decimal{sign: 1, coef: Integer.pow(10, 39), exp: 0}
    wider = %Decimal{wide | coef: wide.coef + 1}
    amount = %Money{currency: :USD, amount: %Decimal{sign: 1, coef: 2 * wide.coef + 1, exp: 0}}

    shares =
      Decimal.Context.with(%Decimal.Context{precision: 5}, fn ->
        Money.spread(amount, [wide, wider])
      end)

    assert Enum.map(shares, &Decimal.to_string(&1.amount, :normal)) ==
             ["1#{String.duplicate("0", 39)}.00", "1#{String.duplicate("0", 38)}1.00"]
  end

  @tag :digital_token
  test "Money.spread/3 spreads a digital token across decimals" do
    token = Money.new("Q9PB7XDNF", 10)

    assert Money.spread(token, [Decimal.new("0.1"), Decimal.new("0.2")]) ==
             Money.spread(token, [1, 2])
  end

  test "Money.spread/3 returns an error for decimals that are not finite or out of range" do
    for bad <- [Decimal.new("NaN"), Decimal.new("Infinity"), Decimal.new("-Infinity")],
        portions <- [[bad], [bad, 1], [Decimal.new(1), bad]] do
      assert {:error, {ArgumentError, "Cannot spread " <> _}} =
               Money.spread(Money.new(:USD, 10), portions)
    end

    for exponent <- [-6177, 6145] do
      assert {:error, {ArgumentError, message}} =
               Money.spread(Money.new(:USD, 10), [%Decimal{sign: 1, coef: 1, exp: exponent}, 1])

      assert message =~ "an exponent is outside the range -6176 to 6144"
    end

    assert {:error, {ArgumentError, "Cannot spread money across portions that sum to zero"}} =
             Money.spread(Money.new(:USD, 10), [Decimal.new("0.5"), Decimal.new("-0.5")])
  end

  defp sign(integer) when integer < 0 do
    -1
  end

  defp sign(_integer) do
    1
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
    for portions <- [
          ["a", "b"],
          [1, "b"],
          [1, nil],
          [Decimal.new(1), "1"],
          [1, Money.new(:USD, 1)],
          [Decimal.new(1), Money.new(:USD, 1)],
          [Money.new(:USD, 1), Decimal.new(1)],
          [1 | :improper],
          [Decimal.new(1) | Decimal.new(2)],
          [Money.new(:USD, 1) | :improper]
        ] do
      assert {:error, {ArgumentError, "Portions must all be numbers or all be monies " <> _}} =
               Money.spread(Money.new(:USD, 10), portions)
    end
  end
end
