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

  # The exact quotient against round_decimal/4 of a quotient that is
  # exact as a decimal: an amount that is a multiple of the parts.
  test "round_quotient/5 of parts * amount is round_decimal/4 of the amount" do
    for amount <- Money.RoundingOracle.amounts(3),
        parts <- [1, 3, 7, 12],
        increment <- [1, 5, 50],
        mode <- Money.RoundingOracle.modes() do
      scaled = %{amount | coef: amount.coef * parts}

      assert Money.Rounding.round_quotient(scaled, parts, 2, increment, mode) ==
               Money.Rounding.round_decimal(amount, 2, increment, mode)
    end
  end

  test "round_quotient/5 and split_decimal/5 return errors for what they cannot split" do
    for parts <- [0, -1, 1.5, nil] do
      assert Money.Rounding.round_quotient(Decimal.new(1), parts, 2, 1, :down) ==
               {:error, :invalid_arguments}

      assert Money.Rounding.split_decimal(Decimal.new(1), parts, 2, 1, :down) ==
               {:error, :invalid_arguments}
    end

    assert Money.Rounding.split_decimal(Decimal.new("Infinity"), 3, 2, 1, :down) ==
             {:error, :infinite_amount}

    assert Money.Rounding.split_decimal(Decimal.new(1, 1, 6145), 3, 2, 1, :down) ==
             {:error, :exponent_out_of_range}

    assert Money.Rounding.split_decimal(Decimal.new(1, 1, -6177), 3, 2, 1, :down) ==
             {:error, :exponent_out_of_range}

    assert Money.Rounding.split_decimal(:not_a_decimal, 3, 2, 1, :down) ==
             {:error, :invalid_arguments}
  end

  test "rounding_terms/2 chooses the digits, increment and mode from a currency and options" do
    {:ok, chf} = Money.Currency.currency_for_code(:CHF)
    {:ok, huf} = Money.Currency.currency_for_code(:HUF)

    assert Money.Rounding.rounding_terms(chf, []) == {:ok, {2, 1, :half_even}}
    assert Money.Rounding.rounding_terms(chf, currency_digits: :cash) == {:ok, {2, 5, :half_even}}
    assert Money.Rounding.rounding_terms(huf, currency_digits: :cash) == {:ok, {0, 5, :half_even}}

    assert Money.Rounding.rounding_terms(huf, currency_digits: :accounting) ==
             {:ok, {0, 1, :half_even}}

    assert Money.Rounding.rounding_terms(huf, []) == {:ok, {2, 1, :half_even}}

    assert Money.Rounding.rounding_terms(chf, currency_digits: nil) == {:ok, {2, 1, :half_even}}

    assert Money.Rounding.rounding_terms(chf, currency_digits: 6143, rounding_mode: :up) ==
             {:ok, {6143, 1, :up}}

    assert Money.Rounding.rounding_terms(chf, [:junk, rounding_mode: :floor, rounding_mode: :up]) ==
             {:ok, {2, 1, :floor}}
  end

  test "rounding_terms/2 returns an error as data for anything it cannot use" do
    {:ok, chf} = Money.Currency.currency_for_code(:CHF)

    assert Money.Rounding.rounding_terms(chf, currency_digits: 6144) ==
             {:error, {:invalid_digits, 6144}}

    assert Money.Rounding.rounding_terms(chf, currency_digits: -1) ==
             {:error, {:invalid_digits, -1}}

    assert Money.Rounding.rounding_terms(chf, rounding_mode: nil) ==
             {:error, {:invalid_rounding_mode, nil}}

    assert Money.Rounding.rounding_terms(%{chf | cash_digits: nil}, currency_digits: :cash) ==
             {:error, {:invalid_currency_digits, nil}}

    assert Money.Rounding.rounding_terms(%{chf | cash_rounding: -5}, currency_digits: :cash) ==
             {:error, {:invalid_increment, -5}}

    assert Money.Rounding.rounding_terms(:CHF, []) == {:error, {:invalid_currency, :CHF}}

    for options <- [:bogus, %{}, "options", nil] do
      assert Money.Rounding.rounding_terms(chf, options) == {:ok, {2, 1, :half_even}}
    end
  end

  test "every CLDR currency is shaped as rounding_terms/2 relies on" do
    for code <- Localize.Currency.known_currency_codes() do
      {:ok, currency} = Money.Currency.currency_for_code(code)
      assert Money.Rounding.currency_shaped?(currency), "#{inspect(code)} is not shaped"

      for digits <- [:iso, :accounting, :cash, 0, 6143],
          mode <- [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up] do
        assert {:ok, _terms} =
                 Money.Rounding.rounding_terms(currency,
                   currency_digits: digits,
                   rounding_mode: mode
                 )
      end
    end
  end

  test "a currency built with Money.Currency.new/2 is shaped" do
    for {code, options} <- [
          XRT1: [],
          XRT2: [digits: 0],
          XRT3: [round_nearest: 5],
          XRT4: [cash_digits: 1, cash_round_nearest: 50]
        ] do
      {:ok, currency} = Money.Currency.new(code, [{:name, "Rounding test"} | options])
      assert Money.Rounding.currency_shaped?(currency)
      assert {:ok, _terms} = Money.Rounding.rounding_terms(currency, currency_digits: :cash)
    end

    refute Money.Rounding.currency_shaped?(:CHF)
  end
end
