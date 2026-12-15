defmodule Money.RoundingTest do
  use ExUnit.Case, async: true

  alias Money.RoundingOracle

  doctest Money.Rounding

  test "round_decimal/4 agrees with the exact oracle" do
    for digits <- [0, 2, 3],
        increment <- [1, 5, 50, 25, 3],
        mode <- RoundingOracle.modes(),
        amount <- RoundingOracle.amounts(digits) do
      assert Money.Rounding.round_decimal(amount, digits, increment, mode) ==
               {:ok, RoundingOracle.round(amount, digits, increment, mode)}
    end
  end

  test "round_decimal/4 treats an amount far below the increment by its sign alone" do
    tiny = Decimal.new(1, 7, -10_000)

    for mode <- RoundingOracle.modes() do
      assert Money.Rounding.round_decimal(tiny, 2, 5, mode) ==
               {:ok, RoundingOracle.round(tiny, 2, 5, mode)}

      assert Money.Rounding.round_decimal(Decimal.new(-1, 7, -10_000), 2, 5, mode) ==
               {:ok, RoundingOracle.round(Decimal.new(-1, 7, -10_000), 2, 5, mode)}
    end
  end

  test "below_power_of_ten?/2 compares with a power of ten" do
    for coef <- [0, 1, 9, 10, 99, 100, 101, 12_345], power <- 0..6 do
      assert Money.Rounding.below_power_of_ten?(coef, power) == coef < Integer.pow(10, power)
    end
  end

  test "round_decimal/4 returns NaN unchanged and errors for what it cannot round" do
    assert Money.Rounding.round_decimal(Decimal.new("NaN"), 2, 1, :half_even) ==
             {:ok, Decimal.new("NaN")}

    assert Money.Rounding.round_decimal(Decimal.new("-Infinity"), 2, 1, :half_even) ==
             {:error, :infinite_amount}

    assert Money.Rounding.round_decimal(Decimal.new(1, 1, 6145), 2, 1, :half_even) ==
             {:error, :exponent_out_of_range}

    for {digits, increment, mode} <- [{-1, 1, :up}, {2, 0, :up}, {2, 1, :sideways}, {nil, 1, :up}] do
      assert Money.Rounding.round_decimal(Decimal.new(1), digits, increment, mode) ==
               {:error, :invalid_arguments}
    end
  end
end
