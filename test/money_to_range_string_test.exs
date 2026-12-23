defmodule Money.ToRangeStringTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  @nbsp "\u00A0"

  defp range(currency, first, last, options \\ []) do
    Money.to_range_string(Money.new(currency, first), Money.new(currency, last), options)
  end

  describe "to_range_string/3 shares the currency" do
    test "on the first amount where the locale writes it first" do
      assert range(:USD, 20, 1040, locale: :en) == {:ok, "$20.00–1,040.00"}
      assert range(:GBP, 20, 1040, locale: "en-GB") == {:ok, "£20.00–1,040.00"}
      assert range(:JPY, 20, 1040, locale: :ja) == {:ok, "￥20～1,040"}
      assert range(:THB, 20, 40, locale: :en) == {:ok, "THB#{@nbsp}20.00–40.00"}
      assert range(:CHF, 20, 1040, locale: "de-CH") == {:ok, "CHF#{@nbsp}20.00–1'040.00"}
      assert range(:EUR, 20, 40, locale: :nl) == {:ok, "€#{@nbsp}20,00-40,00"}
    end

    test "on the second amount where the locale writes it last" do
      assert range(:EUR, 20, 1040, locale: :fr) == {:ok, "20,00–1\u202F040,00#{@nbsp}€"}
      assert range(:CHF, 20, 1040, locale: "fr-CH") == {:ok, "20.00–1'040.00#{@nbsp}CHF"}
      assert range(:EUR, 20, 1040, locale: :de) == {:ok, "20,00–1.040,00#{@nbsp}€"}
      assert range(:BDT, 20, 40, locale: :bn) == {:ok, "২০.০০–৪০.০০৳"}
    end

    test "and keeps the marks of direction in a right to left locale" do
      assert range(:EGP, 20, 40, locale: :ar) ==
               {:ok, "\u200F20.00–\u200F40.00#{@nbsp}ج.م.\u200F"}

      assert range(:ILS, 20, 40, locale: :he) ==
               {:ok, "\u200F20.00\u200F–\u200F40.00#{@nbsp}\u200F₪"}
    end

    test "however the currency is written" do
      assert range(:USD, 20, 40, format: :long) == {:ok, "20.00–40.00 US dollars"}
      assert range(:JPY, 20, 40, format: :long, locale: :ja) == {:ok, "20～40円"}
      assert range(:USD, 20, 40, currency_symbol: :iso) == {:ok, "USD#{@nbsp}20.00–40.00"}
      assert range(:USD, 20, 40, currency_symbol: "US$") == {:ok, "US$20.00–40.00"}
      assert range(:USD, 20, 40, currency_symbol: :none) == {:ok, "20.00–40.00"}

      assert range(:USD, 20, 40, format: :currency_long_with_symbol) ==
               {:ok, "$20.00–40.00 US dollars"}
    end

    test "in a compact format, without the space before it" do
      assert range(:USD, 1500, 2_000_000, format: :currency_short) == {:ok, "$1.5K–2M"}

      assert range(:EUR, 1_500_000, 2_000_000, format: :currency_short, locale: :de) ==
               {:ok, "1,5#{@nbsp}Mio.–2#{@nbsp}Mio.#{@nbsp}€"}

      assert range(:EUR, 1_500_000, 2_000_000, format: :currency_short, locale: :fr) ==
               {:ok, "1,5#{@nbsp}M–2#{@nbsp}M#{@nbsp}€"}
    end

    test "but not where a pattern has other text beside it" do
      assert range(:USD, 20, 40, format: "#,##0.00 (¤¤)") == {:ok, "20.00 (USD)–40.00 (USD)"}
      assert range(:USD, 20, 40, format: "¤¤ #,##0.00 'net'") == {:ok, "USD 20.00 net–40.00 net"}
    end

    test "but not where either amount has a sign" do
      assert range(:USD, -20, 40) == {:ok, "-$20.00–$40.00"}
      assert range(:USD, 40, -20) == {:ok, "$40.00–-$20.00"}
      assert range(:USD, -20, 40, format: :accounting) == {:ok, "($20.00)–$40.00"}
      assert range(:USD, -20, -10, format: :accounting) == {:ok, "($20.00)–($10.00)"}
      assert range(:USD, 20, 40, sign_display: :always) == {:ok, "+$20.00–+$40.00"}

      assert range(:EUR, -20, 40, locale: :de) ==
               {:ok, "-20,00#{@nbsp}€–40,00#{@nbsp}€"}
    end

    property "and formats each amount as to_string/2 does" do
      check all(
              [first, last] <- list_of(integer(0..100_000_000), length: 2),
              first != last,
              max_runs: 200
            ) do
        first = Money.from_integer(first, :EUR)
        last = Money.from_integer(last, :EUR)
        number = &Money.to_string!(&1, &2 ++ [currency_symbol: :none])

        assert Money.to_range_string!(first, last, locale: :en) ==
                 Money.to_string!(first, locale: :en) <> "–" <> number.(last, locale: :en)

        assert Money.to_range_string!(first, last, locale: :de) ==
                 String.trim(number.(first, locale: :de)) <>
                   "–" <> Money.to_string!(last, locale: :de)
      end
    end
  end

  describe "to_range_string/3" do
    test "formats amounts that look the same once, as approximate" do
      assert range(:USD, 20, "20.00") == {:ok, "~$20.00"}
      assert range(:USD, "20.001", "20.002") == {:ok, "~$20.00"}
      assert range(:JPY, 20, 20, locale: :ja) == {:ok, "約 ￥20"}
      assert range(:USD, 20, 20, format: :long) == {:ok, "~20.00 US dollars"}
      assert range(:USD, 1, 1, format: :long, no_fraction_if_integer: true) == {:ok, "~1 US dollar"}
    end

    test "formats a range as approximate with :approximate" do
      assert range(:USD, 20, 40, approximate: true) == {:ok, "~$20.00–40.00"}
      assert range(:USD, 20, 20, approximate: true) == {:ok, "~$20.00"}
      assert range(:USD, 20, 40, approximate: false) == {:ok, "$20.00–40.00"}
    end

    test "drops the fraction with :no_fraction_if_integer only when both are integers" do
      assert range(:USD, 20, 40, no_fraction_if_integer: true) == {:ok, "$20–40"}
      assert range(:USD, 20, "40.5", no_fraction_if_integer: true) == {:ok, "$20.00–40.50"}
      assert range(:USD, "20.5", 40, no_fraction_if_integer: true) == {:ok, "$20.50–40.00"}
    end

    test "applies the format options of the first money, and the options over them, to both" do
      first = Money.put_format_options(Money.new(:USD, 20), currency_symbol: :iso)
      last = Money.put_format_options(Money.new(:USD, 40), fractional_digits: 0)

      assert Money.to_range_string(first, last) == {:ok, "USD#{@nbsp}20.00–40.00"}
      assert Money.to_range_string(first, last, currency_symbol: :symbol) == {:ok, "$20.00–40.00"}
    end

    test "formats both amounts with an integer :currency_digits" do
      first = Money.new(:USD, "1.234", currency_digits: 3)

      assert Money.to_range_string(first, Money.new(:USD, 2)) == {:ok, "$1.234–2.000"}
      assert range(:USD, "1.234", 2, currency_digits: 3) == {:ok, "$1.234–2.000"}

      assert range(:USD, 1, 2, currency_digits: 3, no_fraction_if_integer: true) ==
               {:ok, "$1–2"}
    end

    test "keeps the order given and formats infinite amounts" do
      infinite = %Money{currency: :USD, amount: Decimal.new("Infinity")}

      assert range(:USD, 40, 20) == {:ok, "$40.00–20.00"}

      assert Money.to_range_string(Money.new(:USD, 20), infinite, no_fraction_if_integer: true) ==
               {:ok, "$20.00–∞"}
    end

    @tag :digital_token
    test "formats digital tokens" do
      assert range("BTC", 1, "2.5") == {:ok, "₿1–2.5"}
      assert range("BTC", 1, 2, locale: :ja) == {:ok, "₿1～2"}
      assert range("BTC", 1, 1) == {:ok, "~₿1"}
      assert range("BTC", -1, 1) == {:ok, "₿-1–₿1"}
    end
  end

  describe "to_range_string/3 returns an error" do
    test "for different currencies" do
      message =
        "Cannot format a range of monies with different currencies. Received :USD and :EUR."

      assert Money.to_range_string(Money.new(:USD, 20), Money.new(:EUR, 40)) ==
               {:error, {ArgumentError, message}}

      assert_raise ArgumentError, message, fn ->
        Money.to_range_string!(Money.new(:USD, 20), Money.new(:EUR, 40))
      end
    end

    test "for values that are not money" do
      for invalid <- [nil, 5, "", :"", %{}, Decimal.new(1)] do
        assert {:error, {Money.Invalid, "Cannot format " <> _}} =
                 Money.to_range_string(invalid, Money.new(:USD, 1))

        assert {:error, {Money.Invalid, "Cannot format " <> _}} =
                 Money.to_range_string(Money.new(:USD, 1), invalid)

        assert_raise Money.Invalid, fn ->
          Money.to_range_string!(Money.new(:USD, 1), invalid)
        end
      end
    end

    test "for amounts that are not decimals or are not a number" do
      for amount <- [nil, 5, "5", Decimal.new("NaN")] do
        invalid = %Money{currency: :USD, amount: amount}

        assert {:error, {Money.InvalidAmountError, _}} =
                 Money.to_range_string(invalid, Money.new(:USD, 1))

        assert {:error, {Money.InvalidAmountError, _}} =
                 Money.to_range_string(Money.new(:USD, 1), invalid)
      end
    end

    test "for a currency that is a token tuple, as to_string/2 does" do
      first = %Money{currency: {:token, "BTC"}, amount: Decimal.new(1)}
      last = %Money{first | amount: Decimal.new(2)}

      assert {:error, {Money.FormatError, _message}} = Money.to_range_string(first, last)
      assert Money.to_range_string(first, last) == Money.to_string(first)
    end

    test "for invalid options" do
      for options <- [nil, :bad, "", %{}, [:bad], [1 | 2]] do
        assert {:error, {ArgumentError, "Invalid options. Found " <> _}} =
                 range(:USD, 1, 2, options)
      end

      with_options = %Money{currency: :USD, amount: Decimal.new(1), format_options: [:bad]}

      assert Money.to_range_string(with_options, Money.new(:USD, 2)) ==
               {:error, {ArgumentError, "Invalid options. Found [:bad]"}}

      assert {:error, {ArgumentError, ":approximate" <> _}} = unprefixed(approximate: :yes)
      assert {:error, {ArgumentError, ":wrapper" <> _}} = unprefixed(wrapper: fn s, _ -> s end)
      assert {:error, %Localize.InvalidLocaleError{}} = range(:USD, 1, 2, locale: "!!")
      assert {:error, %Localize.InvalidValueError{}} = range(:USD, 1, 2, format: :spellout)

      assert_raise Localize.InvalidLocaleError, fn ->
        Money.to_range_string!(Money.new(:USD, 1), Money.new(:USD, 2), locale: "!!")
      end
    end
  end

  defp unprefixed(options) do
    with {:error, {exception, "The " <> message}} <- range(:USD, 1, 2, options) do
      {:error, {exception, message}}
    end
  end
end
