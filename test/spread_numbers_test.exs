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

  describe "Money.spread/3 with a rounding mode that rounds away from zero" do
    test "gives a zero portion a zero share" do
      assert spread_amounts("0.01", [1, 0, 1], :half_up) == ["0.00", "0.00", "0.01"]
      assert spread_amounts("0.01", [1, 0, 0, 1], :half_up) == ["0.00", "0.00", "0.00", "0.01"]
      assert spread_amounts("10.05", [50, 0, 50], :half_up) == ["5.02", "0.00", "5.03"]
      assert spread_amounts("-10.05", [50, 0, 50], :half_up) == ["-5.02", "0.00", "-5.03"]
      assert spread_amounts("10.01", [50, 0, 50], :up) == ["5.00", "0.00", "5.01"]
    end

    test "gives no portion a share of the opposite sign" do
      assert spread_amounts("0.02", [1, 1, 3], :up) == ["0.00", "0.00", "0.02"]
      assert spread_amounts("0.02", [3, -1], :up) == ["0.03", "-0.01"]
    end

    # Every list of three small portions, and of four with a zero among
    # them, for every rounding mode and small amounts of either sign.
    test "gives each share the sign of its portion, or zero" do
      portions =
        for first <- -2..3, second <- -2..3, third <- -2..3, rest <- [[], [0], [1, 0]] do
          [first, second | rest] ++ [third]
        end

      failures =
        for portions <- portions,
            total = Enum.sum(portions),
            total != 0,
            cents <- [-5, -2, -1, 1, 2, 3, 5],
            mode <- [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up],
            shares = spread_cents(cents, portions, mode),
            Enum.sum(shares) != cents or not follows?(shares, portions, cents * total) do
          {cents, portions, mode, shares}
        end

      assert Enum.take(failures, 10) == []
    end

    defp spread_amounts(amount, portions, mode) do
      :USD
      |> Money.new(amount)
      |> Money.spread(portions, rounding_mode: mode)
      |> Enum.map(&Decimal.to_string(&1.amount))
    end

    defp spread_cents(cents, portions, mode) do
      :USD
      |> Money.new(Decimal.new(1, 1, -2) |> Decimal.mult(cents))
      |> Money.spread(portions, rounding_mode: mode)
      |> Enum.map(&(&1.amount.sign * &1.amount.coef))
    end

    defp follows?(shares, portions, direction) do
      shares
      |> Enum.zip(portions)
      |> Enum.all?(fn {share, portion} -> share == 0 or share * portion * direction > 0 end)
    end
  end
end
