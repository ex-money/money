defmodule MoneyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  import ExUnit.CaptureLog
  alias Money.Financial

  doctest Money

  setup_all do
    start_supervised!(Money.ExchangeRates.Retriever)
    :ok
  end

  test "create a new money struct with a binary currency code" do
    money = Money.new(1234, "USD")
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct wth a binary currency code and binary amount" do
    money = Money.new("1234", "USD")
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)

    money = Money.new("USD", "1234")
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct wth a invalid binary currency code and binary amount" do
    money = Money.new("1234", "ZZZ")
    assert money == {:error, {Money.UnknownCurrencyError, "The currency \"ZZZ\" is not known."}}

    money = Money.new("ZZZ", "1234")
    assert money == {:error, {Money.UnknownCurrencyError, "The currency \"ZZZ\" is not known."}}
  end

  test "create a new! money struct with a binary currency code" do
    money = Money.new!(1234, "USD")
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct with an atom currency code" do
    money = Money.new(1234, :USD)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new! money struct with an atom currency code" do
    money = Money.new!(1234, :USD)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct with a binary currency code with reversed params" do
    money = Money.new("USD", 1234)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct with a atom currency code with reversed params" do
    money = Money.new(:USD, 1234)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct with a lower case binary currency code with reversed params" do
    money = Money.new("usd", 1234)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new currency with a locale to normalise an amount string" do
    money = Money.new(:USD, "1.234.567,99", locale: "de")
    assert money.currency == :USD
    assert money.amount == Decimal.new("1234567.99")

    money = Money.new(:USD, "1,234,567.99", locale: "en")
    assert money.currency == :USD
    assert money.amount == Decimal.new("1234567.99")
  end

  test "create a new money struct from a number and atom currency with bang method" do
    money = Money.new!(:USD, 1234)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct from a number and binary currency with bang method" do
    money = Money.new!("USD", 1234)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct from a decimal and binary currency with bang method" do
    money = Money.new!("USD", Decimal.new(1234))
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)

    money = Money.new!(Decimal.new(1234), "USD")
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct from a decimal and atom currency with bang method" do
    money = Money.new!(:USD, Decimal.new(1234))
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)

    money = Money.new!(Decimal.new(1234), :USD)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "create a new money struct from an atom currency and a string amount" do
    money = Money.new!(:USD, "1234")
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)

    money = Money.new!("1234", :USD)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  # Localize before 1.14.0 parses "NaN" and "Inf" to a NaN or an Infinity
  # decimal, which Money refuses as an invalid amount. Localize 1.14.0 refuses
  # them when parsing, so the amount is reported as unparseable instead.
  test "that creating a money with a NaN is invalid" do
    for amount <- ["NaN", "-NaN"] do
      assert {:error, {exception, message}} = Money.new(:USD, amount)
      assert exception in [Money.InvalidAmountError, Money.Invalid]
      assert message =~ "NaN"
    end
  end

  test "that creating a money with a Inf is invalid" do
    for amount <- ["Inf", "-Inf"] do
      assert {:error, {exception, message}} = Money.new(:USD, amount)
      assert exception in [Money.InvalidAmountError, Money.Invalid]
      assert message =~ "Inf"
    end
  end

  test "that creating a money with a string amount that is invalid returns and error" do
    assert Money.new(:USD, "2134ff") ==
             {:error, {Money.Invalid, "Unable to create money from :USD and \"2134ff\""}}
  end

  test "raise when creating a new money struct from invalid input" do
    assert_raise Money.UnknownCurrencyError, "The currency \"ABCDE\" is not known.", fn ->
      Money.new!("ABCDE", 100)
    end

    assert_raise Money.UnknownCurrencyError, "The currency \"ABCDE\" is not known.", fn ->
      Money.new!(Decimal.new(100), "ABCDE")
    end

    assert_raise Money.UnknownCurrencyError, "The currency \"ABCDE\" is not known.", fn ->
      Money.new!("ABCDE", Decimal.new(100))
    end
  end

  test "create a new money struct with a decimal" do
    money = Money.new(:USD, Decimal.new(1234))
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)

    money = Money.new("usd", Decimal.new(1234))
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)

    money = Money.new(Decimal.new(1234), :USD)
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)

    money = Money.new(Decimal.new(1234), "usd")
    assert money.currency == :USD
    assert money.amount == Decimal.new(1234)
  end

  test "creating a money struct with an invalid atom currency code returns error tuple" do
    assert Money.new(:ZYZ, 100) ==
             {:error, {Money.UnknownCurrencyError, "The currency :ZYZ is not known."}}
  end

  test "creating a money struct with an invalid binary currency code returns error tuple" do
    assert Money.new("XYZABC", 100) ==
             {:error, {Money.UnknownCurrencyError, "The currency \"XYZABC\" is not known."}}
  end

  test "creating a money struct with a code that is also a digital token short code" do
    money = Money.new(:TRY, 100)
    assert :TRY = money.currency

    money = Money.new("TRY", 100)
    assert :TRY = money.currency
  end

  test "string output of money is correctly formatted" do
    money = Money.new(1234, :USD)
    assert Money.to_string(money) == {:ok, "$1,234.00"}
  end

  test "to_string works via protocol" do
    money = Money.new(1234, :USD)
    assert to_string(money) == "$1,234.00"
  end

  test "to_string! raises if there is an error" do
    money = Money.new(1234, :USD)

    assert_raise Localize.InvalidValueError, fn ->
      Money.to_string!(money, format: "0#")
    end
  end

  describe "to_string/2 with a validated options struct" do
    alias Localize.Number.Format.Options

    setup do
      {:ok, options} = Options.validate_options(0, currency: :CHF, locale: :en)
      %{chf_options: options}
    end

    test "formats CHF 70 and CHF 70.00 as CHF 70.00", %{chf_options: options} do
      assert Money.to_string(Money.new(:CHF, 70), options) == {:ok, "CHF 70.00"}
      assert Money.to_string(Money.new(:CHF, "70.00"), options) == {:ok, "CHF 70.00"}
    end

    test "formats CHF 70 as CHF 70 and CHF 70.50 as CHF 70.50 with no_fraction_if_integer", %{
      chf_options: options
    } do
      assert Money.to_string(Money.new(:CHF, 70, no_fraction_if_integer: true), options) ==
               {:ok, "CHF 70"}

      assert Money.to_string(Money.new(:CHF, "70.50", no_fraction_if_integer: true), options) ==
               {:ok, "CHF 70.50"}
    end

    test "returns an error for EUR 1234.56 with CHF options", %{chf_options: options} do
      assert {:error, {Money.FormatError, message}} =
               Money.to_string(Money.new(:EUR, "1234.56"), options)

      assert message =~ "currency: :EUR"
    end

    test "returns an error for CHF 70 with options validated without a currency" do
      {:ok, options} = Options.validate_options(0, locale: :en)

      assert {:error, {Money.FormatError, _message}} =
               Money.to_string(Money.new(:CHF, 70), options)
    end
  end

  test "abs value of a negative value returns positive value" do
    assert Money.abs(Money.new(:USD, -100)) == Money.new(:USD, 100)
  end

  test "abs value of a positive value returns positive value" do
    assert Money.abs(Money.new(:USD, 100)) == Money.new(:USD, 100)
  end

  describe "predicates on invalid input" do
    test "raise ArgumentError for what is not a money with a Decimal amount" do
      one = Money.new(:USD, 1)

      for bad <- [1, nil, :USD, "x", %{}, %Money{currency: :USD, amount: 1}] do
        for {function, call} <- [
              {"zero?/1", fn -> Money.zero?(bad) end},
              {"positive?/1", fn -> Money.positive?(bad) end},
              {"negative?/1", fn -> Money.negative?(bad) end},
              {"integer?/1", fn -> Money.integer?(bad) end},
              {"equal?/2", fn -> Money.equal?(bad, one) end},
              {"equal?/2", fn -> Money.equal?(one, bad) end}
            ] do
          message = "Money.#{function} expects a money with a Decimal amount. Found #{inspect(bad)}"
          assert_raise ArgumentError, message, call
        end
      end
    end

    test "within?/3 raises ArgumentError for what it cannot compare" do
      one = Money.new(:USD, 1)
      two = Money.new(:USD, 2)

      assert_raise ArgumentError,
                   "Money.within?/3 expects three monies. Found 1, " <>
                     "Money.new(:USD, \"1\") and Money.new(:USD, \"2\")",
                   fn ->
                     Money.within?(1, one, two)
                   end

      assert_raise ArgumentError, ~r/Cannot compare amount 1/, fn ->
        Money.within?(%Money{currency: :USD, amount: 1}, one, two)
      end

      assert_raise ArgumentError, ~r/Minimum must be less than maximum/, fn ->
        Money.within?(one, two, one)
      end
    end

    test "answer for every valid amount" do
      assert Money.zero?(Money.new(:USD, "-0.00"))
      refute Money.zero?(%Money{currency: :USD, amount: Decimal.new("NaN")})
      assert Money.positive?(%Money{currency: :USD, amount: Decimal.new("Infinity")})
      refute Money.positive?(%Money{currency: :USD, amount: Decimal.new("NaN")})
      refute Money.positive?(Money.new(:USD, 0))
      assert Money.negative?(Money.new(:USD, "-0.01"))
      refute Money.negative?(%Money{currency: :USD, amount: Decimal.new("-NaN")})
      refute Money.negative?(Money.new(:USD, "-0"))
      assert Money.positive?(%Money{currency: :NOPE, amount: Decimal.new(1)})
      refute Money.equal?(Money.new(:USD, 1), Money.new(:EUR, 1))
    end
  end

  describe "accessors on invalid input" do
    test "return errors for what is not a money" do
      assert Money.to_decimal(1) == {:error, {Money.Invalid, "Cannot take the amount of 1"}}

      assert Money.to_currency_code(nil) ==
               {:error, {Money.Invalid, "Cannot take the currency code of nil"}}

      assert Money.normalize(:USD) == {:error, {Money.Invalid, "Cannot normalize :USD"}}

      assert Money.normalize(%Money{currency: :USD, amount: 1}) ==
               {:error, {Money.InvalidAmountError, "Cannot normalize amount 1"}}

      assert Money.put_format_options("x", []) ==
               {:error, {Money.Invalid, "Cannot put format options on \"x\""}}

      assert Money.put_format_options(Money.new(:USD, 1), :bogus) ==
               {:error, {ArgumentError, "Invalid options. Found :bogus"}}
    end
  end

  describe "constructors and conversions on invalid input" do
    test "return errors where they raised" do
      one = Money.new(:USD, 1)
      rates = %{USD: Decimal.new(1), EUR: Decimal.new(2)}
      invalid_options = {:error, {ArgumentError, "Invalid options. Found :bogus"}}

      assert Money.new(:USD, 1, :bogus) == invalid_options
      assert Money.zero(:USD, :bogus) == invalid_options
      assert Money.parse("USD 1", :bogus) == invalid_options
      assert Money.from_integer(100, :USD, :bogus) == invalid_options
      assert Money.from_float(:USD, 1.5, :bogus) == invalid_options
      assert Money.to_string(one, :bogus) == invalid_options
      assert Money.localize(one, :bogus) == invalid_options

      assert Money.from_integer(1.5, :USD) ==
               {:error,
                {Money.InvalidAmountError,
                 "Cannot create money from 1.5: an integer amount is expected"}}

      assert Money.from_float(:USD, 1) ==
               {:error,
                {Money.InvalidAmountError,
                 "Cannot create money from :USD and 1: a float amount is expected"}}

      assert {:error, {Money.UnknownCurrencyError, _message}} = Money.from_float(1, 1.5)

      assert Money.to_string(1) == {:error, {Money.Invalid, "Cannot format 1"}}

      assert Money.to_string(%Money{currency: :USD, amount: nil}) ==
               {:error, {Money.InvalidAmountError, "Amount cannot be converted to a number: nil"}}

      assert Money.localize(1) == {:error, {Money.Invalid, "Cannot localize 1"}}
      assert Money.to_currency(1, :EUR, rates) == {:error, {Money.Invalid, "Cannot convert 1"}}

      assert Money.to_currency(%Money{currency: :USD, amount: nil}, :EUR, rates) ==
               {:error, {Money.InvalidAmountError, "Amount cannot be converted to a number: nil"}}

      assert {:error, {Money.UnknownCurrencyError, _message}} =
               Money.to_currency(one, 1.5, rates)

      assert Money.to_currency(one, :EUR, 1) ==
               {:error, {ArgumentError, "Invalid exchange rates. Found 1"}}

      assert Money.cross_rate(:USD, :EUR, :bogus) ==
               {:error, {ArgumentError, "Invalid exchange rates. Found :bogus"}}

      assert Money.cross_rate(:USD, :EUR, {:error, {Money.ExchangeRateError, "none"}}) ==
               {:error, {Money.ExchangeRateError, "none"}}
    end
  end

  describe "negate/1 and abs/1" do
    test "are exact for amounts of any width and ignore the caller's context" do
      amount = %Decimal{sign: -1, coef: Integer.pow(10, 40) + 1, exp: -2}
      money = %Money{currency: :USD, amount: amount}

      assert {:ok, %Money{amount: %Decimal{sign: 1, coef: coef, exp: -2}}} = Money.negate(money)
      assert coef == Integer.pow(10, 40) + 1
      assert %Money{amount: %Decimal{sign: 1, coef: ^coef, exp: -2}} = Money.abs(money)

      Decimal.Context.with(%Decimal.Context{precision: 5}, fn ->
        assert Money.negate!(Money.new(:USD, "123.4567")) == Money.new(:USD, "-123.4567")
        assert Money.abs(Money.new(:USD, "-123.4567")) == Money.new(:USD, "123.4567")
      end)
    end

    test "keep the format options, a positive zero and a NaN" do
      money = Money.new(:USD, "-1.50", fractional_digits: 4)

      assert {:ok, %Money{format_options: [fractional_digits: 4]}} = Money.negate(money)
      assert %Money{format_options: [fractional_digits: 4]} = Money.abs(money)

      for zero <- ["0", "-0", "-0.00"] do
        money = %Money{currency: :USD, amount: Decimal.new(zero)}
        assert {:ok, %Money{amount: %Decimal{sign: 1, coef: 0}}} = Money.negate(money)
        assert %Money{amount: %Decimal{sign: 1, coef: 0}} = Money.abs(money)
      end

      nan = %Money{currency: :USD, amount: Decimal.new("NaN")}
      assert Money.negate(nan) == {:ok, nan}
      assert Money.abs(nan) == nan

      infinity = %Money{currency: :USD, amount: Decimal.new("Infinity")}
      negative_infinity = %Money{currency: :USD, amount: Decimal.new("-Infinity")}
      assert Money.negate(infinity) == {:ok, negative_infinity}
      assert Money.abs(negative_infinity) == infinity
    end

    test "return errors for what is not a money" do
      bad_amount = %Money{currency: :USD, amount: 1}

      assert Money.negate(bad_amount) ==
               {:error, {Money.InvalidAmountError, "Cannot negate amount 1"}}

      assert Money.abs(bad_amount) ==
               {:error, {Money.InvalidAmountError, "Cannot take the absolute value of amount 1"}}

      assert Money.negate(1) == {:error, {Money.Invalid, "Cannot negate 1"}}
      assert Money.abs(1) == {:error, {Money.Invalid, "Cannot take the absolute value of 1"}}
      assert_raise Money.Invalid, "Cannot negate 1", fn -> Money.negate!(1) end
    end
  end

  test "adding two money structs with same currency" do
    assert Money.add!(Money.new(:USD, 100), Money.new(:USD, 100)) == Money.new(:USD, 200)
  end

  test "subtracting two money structs with same currency" do
    assert Money.sub!(Money.new(:USD, 100), Money.new(:USD, 40)) == Money.new(:USD, 60)
  end

  test "adding two money structs with different currency raises" do
    assert_raise ArgumentError, ~r/Cannot add monies/, fn ->
      Money.add!(Money.new(:USD, 100), Money.new(:AUD, 100))
    end
  end

  test "subtracting two money structs with different currency raises" do
    assert_raise ArgumentError, ~r/Cannot subtract two monies/, fn ->
      Money.sub!(Money.new(:USD, 100), Money.new(:AUD, 100))
    end
  end

  test "cash flows with different currencies raises" do
    flows = [{1, Money.new(:USD, 100)}, {2, Money.new(:AUD, 100)}]

    assert_raise ArgumentError, ~r/More than one currency found in cash flows/, fn ->
      Money.Financial.present_value(flows, 0.12)
    end

    assert_raise ArgumentError, ~r/More than one currency found in cash flows/, fn ->
      Money.Financial.future_value(flows, 0.12)
    end

    assert_raise ArgumentError, ~r/More than one currency found in cash flows/, fn ->
      Money.Financial.net_present_value(flows, 0.12, Money.new(:EUR, 100))
    end
  end

  test "multiply a money by an integer" do
    assert Money.mult!(Money.new(:USD, 100), 2) == Money.new(:USD, 200)
  end

  test "multiply a money by an decimal" do
    assert Money.mult!(Money.new(:USD, 100), Decimal.new(2)) == Money.new(:USD, 200)
  end

  test "multiply a money by a float" do
    m1 = Money.mult!(Money.new(:USD, 100), 2.5)
    m2 = Money.new(:USD, 250)
    assert Money.equal?(m1, m2) == true
  end

  test "multiple a money by something that raises an exception" do
    # `:invalid` is deliberately an invalid multiplier. Route the call through
    # apply/3 so the set-theoretic type checker does not flag the intentionally
    # incompatible argument; the runtime behaviour (raising ArgumentError) is
    # unchanged.
    assert_raise ArgumentError, ~r/Cannot multiply money by/, fn ->
      apply(Money, :mult!, [Money.new(:USD, 100), :invalid])
    end
  end

  test "divide a money by an integer" do
    assert Money.div!(Money.new(:USD, 100), 2) == Money.new(:USD, 50)
  end

  test "divide a money by an decimal" do
    assert Money.div!(Money.new(:USD, 100), Decimal.new(2)) == Money.new(:USD, 50)
  end

  test "divide a money by a float" do
    m1 = Money.div!(Money.new(:USD, 100), 2.5)
    m2 = Money.new(:USD, 40)
    assert Money.equal?(m1, m2) == true
  end

  test "divide a money by something that raises an exception" do
    assert_raise ArgumentError, ~r/Cannot divide money by/, fn ->
      Money.div!(Money.new(:USD, 100), :invalid)
    end
  end

  test "Money.div/2 returns an error for a zero divisor" do
    for money <- [Money.new(:USD, 200), Money.new(:USD, 0)],
        divisor <- [0, 0.0, -0.0, Decimal.new(0), Decimal.new("-0.00")] do
      assert Money.div(money, divisor) ==
               {:error, {ArgumentError, "Cannot divide money by zero"}}
    end

    assert_raise ArgumentError, "Cannot divide money by zero", fn ->
      Money.div!(Money.new(:USD, 200), 0)
    end
  end

  test "Money.div/2 returns an error when Decimal cannot divide" do
    infinite = %Money{currency: :USD, amount: Decimal.new("Infinity")}

    assert {:error, {ArgumentError, "Cannot divide money by Decimal.new(\"Infinity\"): " <> _}} =
             Money.div(infinite, Decimal.new("Infinity"))
  end

  # Money divides to 34 digits with banker's rounding whatever the
  # caller's precision, rounding and traps.
  test "Money.div/2 does not depend on the caller's Decimal context" do
    task =
      Task.async(fn ->
        Decimal.Context.set(%Decimal.Context{precision: 3, rounding: :up, traps: [:inexact]})
        {Money.div(Money.new(:USD, 200), 3), Money.div(Money.new(:USD, 200), 2)}
      end)

    assert Task.await(task) ==
             {{:ok, Money.new(:USD, "66.66666666666666666666666666666667")},
              {:ok, Money.new(:USD, "100")}}
  end

  test "Money.div/2 returns an error for something that is not a money" do
    for value <- [:bogus, nil, Decimal.new(1), %{currency: :USD, amount: 1}] do
      assert {:error, {Money.Invalid, "Cannot divide " <> _}} = Money.div(value, 2)
    end

    assert {:error, {Money.InvalidAmountError, "Cannot divide amount nil"}} =
             Money.div(%Money{currency: :USD, amount: nil}, 2)

    assert_raise Money.Invalid, fn ->
      Money.div!(:bogus, 2)
    end
  end

  describe "Money.add/2, Money.sub/2 and Money.mult/2" do
    test "return an error when Decimal refuses the operation" do
      infinite = %Money{currency: :USD, amount: Decimal.new("Infinity")}
      negative_infinite = %Money{currency: :USD, amount: Decimal.new("-Infinity")}

      assert {:error, {ArgumentError, "Cannot add monies: invalid_operation: " <> _}} =
               Money.add(infinite, negative_infinite)

      assert {:error, {ArgumentError, "Cannot subtract monies: invalid_operation: " <> _}} =
               Money.sub(infinite, infinite)

      assert {:error, {ArgumentError, "Cannot multiply money by 0: invalid_operation: " <> _}} =
               Money.mult(infinite, 0)

      assert_raise ArgumentError, ~r/Cannot add monies/, fn ->
        Money.add!(infinite, negative_infinite)
      end
    end

    # The results are exact whatever the caller's precision and traps.
    test "are exact and do not depend on the caller's Decimal context" do
      task =
        Task.async(fn ->
          Decimal.Context.set(%Decimal.Context{precision: 3, traps: [:rounded, :inexact]})
          money = Money.new(:USD, "1234.56")

          {Money.add(money, Money.new(:USD, "0.01")), Money.sub(money, Money.new(:USD, "0.01")),
           Money.mult(money, Decimal.new("1.0825"))}
        end)

      assert Task.await(task) ==
               {{:ok, Money.new(:USD, "1234.57")}, {:ok, Money.new(:USD, "1234.55")},
                {:ok, Money.new(:USD, "1336.411200")}}
    end

    test "keep every digit of amounts wider than Decimal's precision" do
      wide = %Money{currency: :USD, amount: Decimal.new(1, Integer.pow(10, 40) + 1, -2)}

      assert {:ok, %Money{amount: sum}} = Money.add(wide, wide)
      assert sum == Decimal.new(1, 2 * (Integer.pow(10, 40) + 1), -2)

      assert {:ok, %Money{amount: product}} = Money.mult(wide, 3)
      assert product == Decimal.new(1, 3 * (Integer.pow(10, 40) + 1), -2)
    end

    test "return an error for a result exponent out of range" do
      huge = %Money{currency: :USD, amount: Decimal.new(1, 1, 6000)}

      assert {:error, {ArgumentError, "Cannot multiply money by " <> _}} =
               Money.mult(huge, Decimal.new(1, 1, 1000))
    end

    test "return an error for something that is not a money" do
      money = Money.new(:USD, 200)

      for value <- [:bogus, nil, 1, Decimal.new(1), %{currency: :USD, amount: 1}] do
        assert {:error, {Money.Invalid, "Cannot add " <> _}} = Money.add(money, value)
        assert {:error, {Money.Invalid, "Cannot add " <> _}} = Money.add(value, money)
        assert {:error, {Money.Invalid, "Cannot subtract " <> _}} = Money.sub(money, value)
        assert {:error, {Money.Invalid, "Cannot subtract " <> _}} = Money.sub(value, money)
        assert {:error, {Money.Invalid, "Cannot multiply " <> _}} = Money.mult(value, 2)
      end

      assert_raise Money.Invalid, fn -> Money.add!(money, :bogus) end
      assert_raise Money.Invalid, fn -> Money.sub!(:bogus, money) end
      assert_raise Money.Invalid, fn -> Money.mult!(:bogus, 2) end
    end

    test "return an error for an amount that is not a Decimal" do
      money = Money.new(:USD, 200)
      bad = %Money{currency: :USD, amount: nil}

      assert {:error, {Money.InvalidAmountError, "Cannot add amount nil"}} = Money.add(money, bad)
      assert {:error, {Money.InvalidAmountError, "Cannot add amount nil"}} = Money.add(bad, money)

      assert {:error, {Money.InvalidAmountError, "Cannot subtract amount nil"}} =
               Money.sub(money, bad)

      assert {:error, {Money.InvalidAmountError, "Cannot multiply amount nil"}} =
               Money.mult(bad, 2)
    end
  end

  describe "Money.put_fraction/2" do
    test "sets the fraction and keeps the integer part" do
      assert Money.put_fraction(Money.new(:USD, "1.234"), 50) == Money.new(:USD, "1.50")
      assert Money.put_fraction(Money.new(:USD, "2.49"), 99) == Money.new(:USD, "2.99")
      assert Money.put_fraction(Money.new(:USD, "2.51"), 99) == Money.new(:USD, "2.99")
      assert Money.put_fraction(Money.new(:USD, "2.99"), 5) == Money.new(:USD, "2.05")
      assert Money.put_fraction(Money.new(:USD, 7), 25) == Money.new(:USD, "7.25")
    end

    test "defaults the fraction to zero" do
      assert Money.put_fraction(Money.new(:USD, "1.99")) == Money.new(:USD, "1.00")
    end

    test "keeps the sign of a negative money" do
      assert Money.put_fraction(Money.new(:USD, "-2.49"), 99) == Money.new(:USD, "-2.99")
      assert Money.put_fraction(Money.new(:USD, "-0.49"), 99) == Money.new(:USD, "-0.99")
    end

    test "uses the currency's digits" do
      assert Money.put_fraction(Money.new(:JPY, "249.5"), 0) == Money.new(:JPY, "249")
      assert Money.put_fraction(Money.new(:KWD, "2.4"), 50) == Money.new(:KWD, "2.050")
      assert Money.put_fraction(Money.new(:KWD, "2.4"), 999) == Money.new(:KWD, "2.999")
    end

    test "keeps the integer part of very large and very small amounts" do
      wide = %Money{currency: :USD, amount: Decimal.new(1, Integer.pow(10, 40) + 7, -3)}

      assert Money.put_fraction(wide, 99).amount ==
               Decimal.new(1, Integer.pow(10, 37) * 100 + 99, -2)

      tiny = %Money{currency: :USD, amount: Decimal.new(1, 7, -10_000_000)}
      assert Money.put_fraction(tiny, 99) == Money.new(:USD, "0.99")

      scaled = %Money{currency: :USD, amount: Decimal.new(1, 12, 3)}
      assert Money.put_fraction(scaled, 1) == Money.new(:USD, "12000.01")
    end

    test "returns an error for a fraction that does not fit the currency's digits" do
      for {code, fraction} <- [USD: 100, USD: 500, USD: -1, JPY: 1, KWD: 1000] do
        assert {:error, {Money.InvalidAmountError, "A fraction of " <> _}} =
                 Money.put_fraction(Money.new(code, "1"), fraction)
      end

      for fraction <- [1.5, "50", nil] do
        assert {:error, {Money.InvalidAmountError, "A fraction of " <> _}} =
                 Money.put_fraction(Money.new(:USD, "1"), fraction)
      end
    end

    test "returns an error for an amount it cannot set a fraction of" do
      infinite = %Money{currency: :USD, amount: Decimal.new("-Infinity")}

      assert {:error, {Money.InvalidAmountError, "Cannot set the fraction of " <> _}} =
               Money.put_fraction(infinite, 99)

      huge = %Money{currency: :USD, amount: Decimal.new(1, 7, 10_000_000)}

      assert {:error, {Money.InvalidAmountError, "Cannot set the fraction of " <> _}} =
               Money.put_fraction(huge, 99)

      nan = %Money{currency: :USD, amount: Decimal.new("NaN")}
      assert Money.put_fraction(nan, 99) == nan
    end

    test "returns an error for something that is not a money" do
      for value <- [:bogus, nil, %{currency: :USD, amount: 1}] do
        assert {:error, {Money.Invalid, "Cannot set the fraction of " <> _}} =
                 Money.put_fraction(value, 99)
      end
    end
  end

  test "Two %Money{} with different currencies are not equal" do
    m1 = Money.new(:USD, 250)
    m2 = Money.new(:JPY, 250)
    assert Money.equal?(m1, m2) == false
  end

  test "Split %Money{} into 4 equal parts" do
    m1 = Money.new(:USD, 100)
    {m2, m3} = Money.split(m1, 4)
    assert Money.compare(m2, Money.new(:USD, 25)) == :eq
    assert Money.compare(m3, Money.new(:USD, 0)) == :eq
  end

  test "Split %Money{} into 3 equal parts" do
    m1 = Money.new(:USD, 100)
    {m2, m3} = Money.split(m1, 3)
    assert Money.compare(m2, Money.new(:USD, Decimal.new("33.33"))) == :eq
    assert Money.compare(m3, Money.new(:USD, Decimal.new("0.01"))) == :eq
  end

  property "check that money split sums to the original value" do
    check all({money, splits} <- GenerateSplits.generate_money(), max_runs: 1_000) do
      {split_amount, remainder} = Money.split(money, splits)
      reassemble = Money.mult!(split_amount, splits) |> Money.add!(remainder)
      assert Money.compare(reassemble, money) == :eq
    end
  end

  test "Test successful money compare" do
    m1 = Money.new(:USD, 100)
    m2 = Money.new(:USD, 200)
    m3 = Money.new(:USD, 100)
    assert Money.compare(m1, m2) == :lt
    assert Money.compare(m2, m1) == :gt
    assert Money.compare(m1, m3) == :eq
  end

  test "Test money compare!" do
    m1 = Money.new(:USD, 100)
    m2 = Money.new(:USD, 200)
    m3 = Money.new(:USD, 100)
    assert Money.compare!(m1, m2) == :lt
    assert Money.compare!(m2, m1) == :gt
    assert Money.compare!(m1, m3) == :eq
  end

  test "cmp! raises an exception" do
    assert_raise ArgumentError, ~r/Cannot compare monies with different currencies/, fn ->
      Money.cmp!(Money.new(:USD, 100), Money.new(:AUD, 25))
    end
  end

  test "Test successul money cmp" do
    m1 = Money.new(:USD, 100)
    m2 = Money.new(:USD, 200)
    m3 = Money.new(:USD, 100)
    assert Money.cmp(m1, m2) == -1
    assert Money.cmp(m2, m1) == 1
    assert Money.cmp(m1, m3) == 0
  end

  test "Test money cmp!" do
    m1 = Money.new(:USD, 100)
    m2 = Money.new(:USD, 200)
    m3 = Money.new(:USD, 100)
    assert Money.cmp!(m1, m2) == -1
    assert Money.cmp!(m2, m1) == 1
    assert Money.cmp!(m1, m3) == 0
  end

  test "compare! raises an exception" do
    assert_raise ArgumentError, ~r/Cannot compare monies with different currencies/, fn ->
      Money.compare!(Money.new(:USD, 100), Money.new(:AUD, 25))
    end
  end

  test "comparisons return an error for NaN and for something that is not a money" do
    nan = %Money{currency: :USD, amount: Decimal.new("NaN")}
    one = Money.new(:USD, 1)
    two = Money.new(:USD, 2)
    nan_error = {ArgumentError, "Cannot compare monies: invalid_operation: operation on NaN"}

    assert Money.compare(nan, one) == {:error, nan_error}
    assert Money.cmp(one, nan) == {:error, nan_error}
    assert Money.min(nan, one) == {:error, nan_error}
    assert Money.max(one, nan) == {:error, nan_error}
    assert Money.clamp(nan, one, two) == {:error, nan_error}
    assert Money.clamp(one, nan, two) == {:error, nan_error}
    assert_raise ArgumentError, ~r/operation on NaN/, fn -> Money.min!(nan, one) end
    assert_raise ArgumentError, ~r/operation on NaN/, fn -> Money.within?(nan, one, two) end

    assert Money.compare(one, 1) ==
             {:error, {Money.Invalid, ~s|Cannot compare Money.new(:USD, "1") and 1|}}

    assert {:error, {Money.Invalid, _message}} = Money.cmp(:one, one)
    assert {:error, {Money.Invalid, _message}} = Money.min(one, nil)
    assert {:error, {Money.Invalid, _message}} = Money.clamp(one, 1, two)
    assert_raise Money.Invalid, fn -> Money.compare!(one, 1) end

    assert Money.compare(one, %Money{currency: :USD, amount: 1}) ==
             {:error, {Money.InvalidAmountError, "Cannot compare amount 1"}}
  end

  test "comparisons order infinite and wide amounts as Decimal does" do
    infinity = %Money{currency: :USD, amount: Decimal.new("Inf")}
    wide = %Money{currency: :USD, amount: %Decimal{sign: -1, coef: 1, exp: 7000}}
    one = Money.new(:USD, 1)

    assert Money.compare(infinity, one) == :gt
    assert Money.compare(infinity, infinity) == :eq
    assert Money.compare(wide, one) == :lt
    assert Money.cmp(one, wide) == 1
    assert Money.min(one, wide) == {:ok, wide}
    assert Money.clamp(infinity, wide, one) == {:ok, one}
  end

  test "Money is rounded according to currency definition for USD" do
    assert Money.round(Money.new(:USD, "123.456")) == Money.new(:USD, "123.46")
  end

  test "Money is rounded according to currency definition for JPY" do
    assert Money.round(Money.new(:JPY, "123.456")) == Money.new(:JPY, 123)
  end

  test "Money is rounded according to currency definition for CHF" do
    assert Money.round(Money.new(:CHF, "123.456")) == Money.new(:CHF, "123.46")
  end

  test "Money is rounded according to currency cash definition for CHF" do
    assert Money.round(Money.new(:CHF, "123.456"), currency_digits: :cash) ==
             Money.new(:CHF, "123.45")

    assert Money.round(Money.new(:CHF, "123.41"), currency_digits: :cash) ==
             Money.new(:CHF, "123.40")

    assert Money.round(Money.new(:CHF, "123.436"), currency_digits: :cash) ==
             Money.new(:CHF, "123.45")
  end

  test "Money is rounded to a cash increment in a currency with no cash digits" do
    assert Money.round(Money.new(:HUF, "0.01"), currency_digits: :cash) == Money.new(:HUF, "0")

    assert Money.round(Money.new(:HUF, "123.73"), currency_digits: :cash) ==
             Money.new(:HUF, "125")

    assert Money.round(Money.new(:HUF, "-122.4"), currency_digits: :cash) ==
             Money.new(:HUF, "-120")
  end

  test "Money is rounded to a cash increment wider than the last digit" do
    assert Money.round(Money.new(:DKK, "123.73"), currency_digits: :cash) ==
             Money.new(:DKK, "123.50")

    assert Money.round(Money.new(:MRU, "123.73"), currency_digits: :cash) ==
             Money.new(:MRU, "123.80")
  end

  # Every CLDR currency with a cash increment, every rounding mode, both
  # signs, amounts with fewer, as many and more fraction digits than the
  # cash digits, ties, a 31-digit amount and positive exponents. The
  # result is the multiple of the increment the mode chooses for the
  # amount itself, written with the cash digits.
  test "Money.round/2 with :cash rounds once to the nearest multiple of the increment" do
    failures =
      for code <- [:CAD, :CHF, :DKK, :HUF, :MRU],
          {:ok, currency} = Money.Currency.currency_for_code(code),
          digits = currency.cash_digits,
          increment = currency.cash_rounding,
          amount <- Money.RoundingOracle.amounts(digits),
          mode <- Money.RoundingOracle.modes(),
          expected = Money.RoundingOracle.round(amount, digits, increment, mode),
          %Money{amount: rounded} =
            Money.round(%Money{currency: code, amount: amount},
              currency_digits: :cash,
              rounding_mode: mode
            ),
          not (Decimal.equal?(rounded, expected) and rounded.exp == -digits) do
        {code, Decimal.to_string(amount), mode, Decimal.to_string(rounded),
         Decimal.to_string(expected)}
      end

    assert Enum.take(failures, 10) == []
  end

  test "Money.round/2 with :cash rounds DKK and MRU to the nearest multiple" do
    assert Money.round(Money.new(:DKK, "1.749"), currency_digits: :cash) ==
             Money.new(:DKK, "1.50")

    assert Money.round(Money.new(:DKK, "1.251"), currency_digits: :cash) ==
             Money.new(:DKK, "1.50")

    assert Money.round(Money.new(:MRU, "0.299"), currency_digits: :cash) ==
             Money.new(:MRU, "0.20")

    assert Money.round(Money.new(:MRU, "0.101"), currency_digits: :cash) ==
             Money.new(:MRU, "0.20")
  end

  test "Money.round/2 returns an error for an invalid :currency_digits" do
    for digits <- [:bogus, -1, "2", 1.5, 6144, 1_000_000] do
      assert {:error, {Money.InvalidDigitsError, _message}} =
               Money.round(Money.new(:USD, "1.234"), currency_digits: digits)
    end
  end

  test "Money.round/2 rounds to any number of digits up to 6143" do
    assert Money.round(Money.new(:USD, "1.25"), currency_digits: 40).amount ==
             Decimal.new(1, 125 * Integer.pow(10, 38), -40)

    assert %Money{amount: %Decimal{exp: -6143}} =
             Money.round(Money.new(:USD, "1.25"), currency_digits: 6143)
  end

  test "Money.round/2 returns an error for an invalid :rounding_mode" do
    for mode <- [:sideways, "half_up", 1] do
      for options <- [[], [currency_digits: :cash]] do
        assert {:error, {ArgumentError, "Invalid :rounding_mode. Found " <> _}} =
                 Money.round(Money.new(:CHF, "1.234"), [{:rounding_mode, mode} | options])
      end
    end
  end

  test "Money.round/2 returns an error for options that are not a keyword list" do
    for options <- [:bogus, %{}, [:cash]] do
      assert {:error, {ArgumentError, "Invalid options. Found " <> _}} =
               Money.round(Money.new(:USD, "1.234"), options)
    end
  end

  test "Money.round/2 returns an error for something that is not a money" do
    for value <- [:bogus, nil, Decimal.new(1), %{currency: :USD, amount: 1}] do
      assert {:error, {Money.Invalid, "Cannot round " <> _}} = Money.round(value, [])
    end
  end

  test "Money.round/2 returns an error for an infinite amount and keeps NaN" do
    for amount <- ["Infinity", "-Infinity"], options <- [[], [currency_digits: :cash]] do
      money = %Money{currency: :CHF, amount: Decimal.new(amount)}

      assert {:error, {Money.InvalidAmountError, "Cannot round an infinite amount"}} =
               Money.round(money, options)
    end

    nan = %Money{currency: :USD, amount: Decimal.new("NaN")}
    assert Money.round(nan) == nan
  end

  # Decimal's default context holds 34 digits and exponents up to 6144.
  test "Money.round/2 rounds amounts wider than the Decimal precision exactly" do
    wide = Decimal.new(1, Integer.pow(10, 40) + 7, -3)

    assert Money.round(%Money{currency: :USD, amount: wide}).amount ==
             Decimal.new(1, Integer.pow(10, 39) + 1, -2)

    assert Money.round(%Money{currency: :JPY, amount: wide}).amount ==
             Decimal.new(1, Integer.pow(10, 37), 0)

    assert Money.round(%Money{currency: :CHF, amount: wide}, currency_digits: :cash).amount ==
             Decimal.new(1, Integer.pow(10, 39), -2)
  end

  test "Money.round/2 rounds amounts with extreme exponents without raising" do
    tiny = %Money{currency: :USD, amount: Decimal.new(1, 7, -6176)}
    assert Money.round(tiny) == Money.new(:USD, "0.00")
    assert Money.round(tiny, rounding_mode: :up) == Money.new(:USD, "0.01")

    tiny_zero = %Money{currency: :USD, amount: Decimal.new(-1, 0, -6176)}
    assert Money.round(tiny_zero).amount == Decimal.new(-1, 0, -2)

    for exponent <- [-10_000_000, -6177, 6145, 10_000_000] do
      beyond = %Money{currency: :USD, amount: Decimal.new(1, 7, exponent)}

      assert {:error, {Money.InvalidAmountError, "Cannot round an amount with exponent " <> _}} =
               Money.round(beyond)
    end

    # The exponent is in range, but not with 6143 digits added to it.
    wide = %Money{currency: :USD, amount: Decimal.new(1, 7, 6000)}

    assert {:error, {Money.InvalidAmountError, _message}} =
             Money.round(wide, currency_digits: 6143)
  end

  test "Money.round/2 returns an error for a malformed amount" do
    for fields <- [[sign: 7], [coef: -15], [coef: 1.5], [coef: nil], [exp: nil]] do
      amount = struct(Decimal.new("1.5"), fields)

      assert {:error, {Money.InvalidAmountError, "Cannot round amount " <> _}} =
               Money.round(%Money{currency: :USD, amount: amount})
    end
  end

  test "Money.round/2 rounds to the CLDR digits by default" do
    assert Money.round(Money.new(:IRR, "1.5")) == Money.new(:IRR, "2")
    assert Money.round(Money.new(:IRR, "1.5"), currency_digits: nil) == Money.new(:IRR, "2")
    assert Money.round(Money.new(:IRR, "1.5"), currency_digits: :iso) == Money.new(:IRR, "1.50")
    assert Money.round(Money.new(:USD, "1.5"), rounding_mode: nil) == Money.new(:USD, "1.50")

    assert Money.split(Money.new(:IRR, 10), 3) == {Money.new(:IRR, 3), Money.new(:IRR, 1)}

    assert Money.spread(Money.new(:IRR, 10), 3) ==
             [Money.new(:IRR, 3), Money.new(:IRR, 4), Money.new(:IRR, 3)]
  end

  test "Money.round/2 keeps the sign of a negative amount that rounds to zero" do
    rounded = Money.round(Money.new(:USD, "-0.004"))

    assert rounded == Money.new(:USD, "-0.00")
    assert Money.zero?(rounded)
    assert Money.equal?(rounded, Money.new(:USD, 0))
    assert Money.to_string(rounded) == {:ok, "-$0.00"}
  end

  # Rounding uses integers alone, so the caller's precision and traps
  # change nothing.
  test "Money.round/2 does not depend on the caller's Decimal context" do
    task =
      Task.async(fn ->
        Decimal.Context.set(%Decimal.Context{
          precision: 3,
          traps: [:inexact, :rounded, :invalid_operation]
        })

        {Money.round(Money.new(:USD, "1234.567")),
         Money.round(Money.new(:DKK, "1.749"), currency_digits: :cash)}
      end)

    assert Task.await(task) == {Money.new(:USD, "1234.57"), Money.new(:DKK, "1.50")}
  end

  test "Money is rounded for historic currencies" do
    assert Money.round(Money.new(:BGN, "12.346")) == Money.new(:BGN, "12.35")
  end

  test "Extract decimal from money" do
    assert Money.to_decimal(Money.new(:USD, 1234)) == Decimal.new(1234)
  end

  test "Calculate irr with one outflow" do
    flows = [
      {1, Money.new(:USD, -123_400)},
      {2, Money.new(:USD, 36_200)},
      {3, Money.new(:USD, 54_800)},
      {4, Money.new(:USD, 48_100)}
    ]

    assert Float.round(Financial.internal_rate_of_return(flows), 4) == 0.0596
  end

  test "Calculate irr with two outflows" do
    flows = [
      {0, Money.new(:USD, -1000)},
      {1, Money.new(:USD, -4000)},
      {2, Money.new(:USD, 5000)},
      {3, Money.new(:USD, 2000)}
    ]

    assert Float.round(Financial.internal_rate_of_return(flows), 4) == 0.2548
  end

  describe "to_currency/2" do
    test "converts using latest rates" do
      assert Money.to_currency(Money.new(:USD, 100), :AUD) == {:ok, Money.new(:AUD, "70.0")}
    end

    test "converts with binary to_currency that is the same as from currency" do
      assert Money.to_currency(Money.new(:USD, 100), "USD") == {:ok, Money.new(:USD, 100)}
    end

    test "returns an error for an unknown currency" do
      assert Money.to_currency(Money.new(:USD, 100), :ZZZ) ==
               {:error, {Money.UnknownCurrencyError, "The currency :ZZZ is not known."}}
    end
  end

  describe "to_currency/3" do
    test "converts using custom rates" do
      rates = %{USD: Decimal.new(1), AUD: Decimal.new(2)}
      assert Money.to_currency(Money.new(:USD, 100), :AUD, rates) == {:ok, Money.new(:AUD, 200)}
    end

    @tag :digital_token
    test "converts a digital token" do
      rates = %{:USD => Decimal.new(50_000), "4H95J0R2X" => Decimal.new(1)}

      assert Money.to_currency(Money.new(:USD, 50_000), "4H95J0R2X", rates) ==
               {:ok, Money.new("4H95J0R2X", "1")}

      assert Money.to_currency(Money.new("4H95J0R2X", 1), :USD, rates) ==
               {:ok, Money.new(:USD, 50_000)}
    end

    test "converts custom currency with supplied rates" do
      assert Money.to_currency(Money.new(:ABCD, 10), :USD, %{ABCD: 10, USD: 1}) ==
               {:ok, Money.new(:USD, "1")}
    end

    test "returns an error for a rate that is not a positive finite number" do
      usd = Money.new(:USD, 100)

      for rate <-
            [nil, 0.9, "x", :bogus, 0, -2, "0", Decimal.new(0), Decimal.new(-2)] ++
              [Decimal.new("NaN"), Decimal.new("Infinity"), "1.5x"] do
        message =
          "The exchange rate for :EUR must be a positive finite number. Found #{inspect(rate)}"

        assert Money.to_currency(usd, :EUR, %{USD: 1, EUR: rate}) ==
                 {:error, {Money.ExchangeRateError, message}}

        assert Money.cross_rate(:USD, :EUR, %{USD: 1, EUR: rate}) ==
                 {:error, {Money.ExchangeRateError, message}}

        message =
          "The exchange rate for :USD must be a positive finite number. Found #{inspect(rate)}"

        assert Money.to_currency(usd, :EUR, %{USD: rate, EUR: 1}) ==
                 {:error, {Money.ExchangeRateError, message}}
      end
    end

    test "reads a rate given as a Decimal, an integer or a numeric string" do
      usd = Money.new(:USD, 100)

      for rate <- [Decimal.new("0.9"), "0.9", "9E-1"] do
        assert Money.to_currency(usd, :EUR, %{USD: 1, EUR: rate}) ==
                 {:ok, Money.new(:EUR, "90.0")}
      end

      assert Money.to_currency(usd, :EUR, %{USD: "1", EUR: 2}) == {:ok, Money.new(:EUR, "200")}
    end

    test "converts with one rounding, exactly where the quotient fits, whatever the context" do
      rates = %{USD: Decimal.new(1), EUR: Decimal.new(2)}

      fits = %Money{
        currency: :USD,
        amount: %Decimal{sign: 1, coef: Integer.pow(10, 30) + 1, exp: -2}
      }

      wide = %Money{
        currency: :USD,
        amount: %Decimal{sign: 1, coef: Integer.pow(10, 40) + 1, exp: -2}
      }

      Decimal.Context.with(%Decimal.Context{precision: 5}, fn ->
        assert {:ok, %Money{amount: amount}} = Money.to_currency(fits, :EUR, rates)
        assert amount == %Decimal{sign: 1, coef: 2 * Integer.pow(10, 30) + 2, exp: -2}

        assert {:ok, %Money{amount: amount}} = Money.to_currency(wide, :EUR, rates)
        assert amount == %Decimal{sign: 1, coef: 2 * Integer.pow(10, 33), exp: 5}

        assert {:ok, %Money{amount: amount}} =
                 Money.to_currency(Money.new(:USD, 1), :EUR, %{USD: 3, EUR: 1})

        assert amount == %Decimal{sign: 1, coef: div(Integer.pow(10, 34), 3), exp: -34}
      end)
    end

    test "returns an error for unknown custom currency without rates" do
      assert Money.to_currency(Money.new(:ABCD, 10), :USD) ==
               {:error,
                {Money.ExchangeRateError, "No exchange rate is available for currency :ABCD"}}
    end

    test "returns an error when historic rates are not available" do
      assert Money.to_currency(
               Money.new(:USD, 100),
               :AUD,
               Money.ExchangeRates.historic_rates(~D[2017-02-01])
             ) == {:error, {Money.ExchangeRateError, "No exchange rates for 2017-02-01 were found"}}
    end
  end

  describe "to_currency!/2" do
    test "converts using latest rates" do
      assert Money.to_currency!(Money.new(:USD, 100), :AUD) == Money.new(:AUD, "70.0")
    end

    test "raises for an unknown currency" do
      assert_raise Money.UnknownCurrencyError, ~r/The currency :ZZZ is not known/, fn ->
        Money.to_currency!(Money.new(:USD, 100), :ZZZ)
      end
    end
  end

  describe "to_currency!/3" do
    test "converts using historic rates" do
      assert :AUD
             |> Money.new(100)
             |> Money.to_currency!(
               :USD,
               Money.ExchangeRates.historic_rates(~D[2017-01-01])
             )
             |> Money.equal?(Money.new(:USD, 140))
    end

    test "raises when historic rates are not available" do
      assert_raise Money.ExchangeRateError, "No exchange rates for 2017-02-01 were found", fn ->
        Money.to_currency!(
          Money.new(:USD, 100),
          :AUD,
          Money.ExchangeRates.historic_rates(~D[2017-02-01])
        )
      end
    end
  end

  describe "cross_rate/2" do
    test "returns a cross rate using latest rates" do
      assert Money.cross_rate(:USD, :AUD) == {:ok, Decimal.new("0.7")}
    end
  end

  describe "cross_rate!/2" do
    test "returns a cross rate using latest rates" do
      assert Money.cross_rate!(:USD, :AUD) == Decimal.new("0.7")
    end
  end

  describe "sum/1" do
    test "sums a multi-currency list using latest rates" do
      assert {:ok, sum} = Money.sum([Money.new(:USD, 100), Money.new(:AUD, 70)])
      assert Money.equal?(sum, Money.new(:USD, 200))
    end
  end

  describe "sum/2" do
    test "returns an error when historic rates are not available" do
      assert Money.sum(
               [Money.new(:USD, 100), Money.new(:AUD, 70)],
               Money.ExchangeRates.historic_rates(~D[2017-02-01])
             ) == {:error, {Money.ExchangeRateError, "No exchange rates for 2017-02-01 were found"}}
    end
  end

  describe "sum/2 errors and exactness" do
    test "returns an error for an empty list, something that is not a money and an add error" do
      one = Money.new(:USD, 1)
      wide = %Money{currency: :USD, amount: %Decimal{sign: 1, coef: 1, exp: 7000}}

      assert Money.sum([], %{}) == {:error, {Money.Invalid, "Cannot sum []"}}
      assert Money.sum([]) == {:error, {Money.Invalid, "Cannot sum []"}}

      assert Money.sum([one, 3], %{}) ==
               {:error, {Money.Invalid, ~s|Cannot sum [Money.new(:USD, "1"), 3]|}}

      assert {:error, {Money.Invalid, _message}} = Money.sum([one | one], %{})

      assert Money.sum([one, wide, one], %{}) ==
               {:error,
                {ArgumentError, "Cannot add monies: an exponent is outside the range -6176 to 6144"}}

      assert_raise Money.Invalid, fn -> Money.sum!([]) end
    end

    test "adds one currency exactly and infinite amounts with Decimal" do
      exact = %Decimal{sign: 1, coef: Integer.pow(10, 80) + 1, exp: -40}

      assert Money.sum([Money.new(:USD, "1E-40"), Money.new(:USD, "1E+40")], %{}) ==
               {:ok, %Money{currency: :USD, amount: exact}}

      infinity = %Money{currency: :USD, amount: Decimal.new("Inf")}
      assert Money.sum([Money.new(:USD, 1), infinity], %{}) == {:ok, infinity}
    end
  end

  describe "sum!/1" do
    test "sums a multi-currency list using latest rates" do
      assert [Money.new(:USD, 100), Money.new(:AUD, 70)]
             |> Money.sum!()
             |> Money.equal?(Money.new(:USD, 200))
    end
  end

  describe "sum!/2" do
    test "raises when historic rates are not available" do
      assert_raise Money.ExchangeRateError,
                   "No exchange rates for 2017-02-01 were found",
                   fn ->
                     Money.sum!(
                       [Money.new(:USD, 100), Money.new(:AUD, 70)],
                       Money.ExchangeRates.historic_rates(~D[2017-02-01])
                     )
                   end
    end
  end

  test "localize money" do
    assert {:ok, local_money} = Money.localize(Money.new(:AUD, 70), locale: "en")
    assert Money.equal?(local_money, Money.new(:USD, 100))
  end

  test "money to_string" do
    assert Money.to_string(Money.new(:USD, 100)) == {:ok, "$100.00"}
  end

  test "create money with a sigil" do
    import Money.Sigil
    m = ~M[100]USD
    assert m == Money.new!(:USD, 100)
  end

  test "raise when a sigil function has an invalid currency" do
    assert_raise Money.UnknownCurrencyError, ~r/The currency .* is not known/, fn ->
      Money.Sigil.sigil_M("42", [?A, ?A, ?A])
    end
  end

  test "raise when a sigil has an invalid currency" do
    import Money.Sigil

    assert_raise Money.UnknownCurrencyError, ~r/The currency .* is not known/, fn ->
      ~M[42]ABD
    end
  end

  test "that we get a deprecation message if we use :auto_start_exchange_rate_service option" do
    Application.put_env(:ex_money, :auto_start_exchange_rate_service, true)

    assert capture_log(fn ->
             Money.Application.maybe_log_deprecation()
           end) =~ "Automatically starting the exchange rate service is deprecated"
  end

  test "that we get a deprecation message if we use :exchange_rate_service keywork option" do
    Application.put_env(:ex_money, :exchange_rate_service, true)

    assert capture_log(fn ->
             Money.Application.maybe_log_deprecation()
           end) =~ "Configuration option :exchange_rate_service is deprecated"
  end

  test "that we get a deprecation message if we use :delay_before_first_retrieval keywork option" do
    Application.put_env(:ex_money, :delay_before_first_retrieval, 300)

    assert capture_log(fn ->
             Money.Application.maybe_log_deprecation()
           end) =~ "Configuration option :delay_before_first_retrieval is deprecated"
  end

  test "the integer and exponent for a number with more than the required decimal places" do
    m = Money.new(:USD, "200.012356")
    assert Money.to_integer_exp(m) == {:USD, 20_001, -2, Money.new(:USD, "0.002356")}
  end

  test "the integer and exponent for a number with no decimal places" do
    m = Money.new(:USD, "200.00")
    assert Money.to_integer_exp(m) == {:USD, 20_000, -2, Money.new(:USD, "0.00")}
  end

  test "the integer and exponent for a number with one less than the required decimal places" do
    m = Money.new(:USD, "200.1")
    assert Money.to_integer_exp(m) == {:USD, 20_010, -2, Money.new(:USD, "0.0")}
  end

  test "the integer and exponent for a currency with no decimal places" do
    m = Money.new(:JPY, "200.1")
    assert Money.to_integer_exp(m) == {:JPY, 200, 0, Money.new(:JPY, "0.1")}
  end

  test "the integer and exponent for a currency with three decimal places" do
    m = Money.new(:JOD, "200.1")
    assert Money.to_integer_exp(m) == {:JOD, 200_100, -3, Money.new(:JOD, "0.0")}

    m = Money.new(:JOD, "200.1234")
    assert Money.to_integer_exp(m) == {:JOD, 200_123, -3, Money.new(:JOD, "0.0004")}

    m = Money.new(:JOD, 200)
    assert Money.to_integer_exp(m) == {:JOD, 200_000, -3, Money.new(:JOD, 0)}
  end

  test "that the Phoenix.HTML.Safe protocol returns the correct result" do
    assert Phoenix.HTML.Safe.to_iodata(Money.new(:USD, 100)) == "$100.00"
  end

  # Integers sent to a service are counted in ISO digits, whatever the
  # digits that `Money.round/2` rounds to.
  test "to_integer_exp/2 and from_integer/3 default to ISO digits and reverse each other" do
    for code <- [:USD, :JPY, :KWD, :IRR, :COP, :IQD], options <- [[], [currency_digits: nil]] do
      money = Money.new(code, 1234)
      {:ok, {digits, 1}} = Localize.Currency.rounding_terms(code, currency_digits: :iso)

      assert {^code, integer, exponent, _remainder} = Money.to_integer_exp(money, options)
      assert exponent == -digits
      assert Money.equal?(Money.from_integer(integer, code, options), money)
    end
  end

  # Only a missing or `nil` choice takes a function's default digits.
  test "an invalid :currency_digits is an error, false included" do
    money = Money.new(:CHF, "1.23")

    for digits <- [false, true, -1, :bad, "2"] do
      options = [currency_digits: digits]

      results = [
        Money.round(money, options),
        Money.split(money, 3, options),
        Money.spread(money, [1, 2], options),
        Money.to_integer_exp(money, options),
        Money.from_integer(123, :CHF, options)
      ]

      for result <- results do
        assert {:error, {Money.InvalidDigitsError, message}} = result
        assert message =~ inspect(digits)
      end

      assert {:error, _exception} = Money.to_string(money, options)
    end
  end

  test "an invalid :rounding_mode is an error, false included" do
    money = Money.new(:CHF, "1.235")

    for mode <- [false, true, :bad, "up", 1] do
      options = [rounding_mode: mode]
      message = "Invalid :rounding_mode. Found #{inspect(mode)}"

      results = [
        Money.round(money, options),
        Money.split(money, 3, options),
        Money.spread(money, [1, 2], options),
        Money.to_integer_exp(money, options)
      ]

      for result <- results do
        assert result == {:error, {ArgumentError, message}}
      end

      assert {:error, _exception} = Money.to_string(money, options)
    end
  end

  test "a nil :rounding_mode is the default" do
    money = Money.new(:CHF, "1.235")
    options = [rounding_mode: nil]

    assert Money.round(money, options) == Money.round(money)
    assert Money.split(money, 3, options) == Money.split(money, 3)
    assert Money.spread(money, [1, 2], options) == Money.spread(money, [1, 2])
    assert Money.to_integer_exp(money, options) == Money.to_integer_exp(money)
    assert Money.to_string(money, options) == Money.to_string(money)
  end

  describe "Money.to_string/2 with :currency_digits" do
    # Every known currency, and custom ones with an increment, as
    # accounting, cash and ISO digits, as an integer, and by default.
    test "formats a rounded money as the money it was rounded from" do
      {:ok, _currency} =
        Money.Currency.new(:XAG1, name: "Agree 1", digits: 2, round_nearest: 5)

      {:ok, _currency} =
        Money.Currency.new(:XAG2, name: "Agree 2", digits: 3, cash_digits: 1, round_nearest: 25)

      amounts = ~w(0 0.004 -0.004 0.05 0.125 -0.5 1.005 2.5 -2.675 7.123 19.99 1234.5678 -999.995)
      choices = [[], [currency_digits: nil]] ++ digit_choices()

      failures =
        [:XAG1, :XAG2 | Localize.Currency.known_currency_codes()]
        |> Task.async_stream(&disagreements(&1, amounts, choices), timeout: 60_000)
        |> Enum.flat_map(fn {:ok, disagreements} -> disagreements end)

      assert Enum.take(failures, 10) == []
    end

    defp digit_choices do
      for choice <- [:accounting, :cash, :iso, 0, 1, 3] do
        [currency_digits: choice]
      end
    end

    defp disagreements(code, amounts, choices) do
      for amount <- amounts,
          options <- choices,
          money = Money.new(code, amount),
          format_options = [{:locale, :en} | options],
          direct = Money.to_string(money, format_options),
          rounded = money |> Money.round(options) |> Money.to_string(format_options),
          not match?({:ok, _string}, direct) or direct != rounded do
        {code, amount, options, direct, rounded}
      end
    end

    test "formats with an integer number of digits, stored or given" do
      assert Money.to_string(Money.new(:USD, "1.234", currency_digits: 3)) == {:ok, "$1.234"}
      assert Money.to_string(Money.new(:USD, "1.234"), currency_digits: 3) == {:ok, "$1.234"}
      assert Money.to_string(Money.new(:USD, "1.234"), currency_digits: 0) == {:ok, "$1"}
      assert Money.to_string(Money.new(:JPY, "1.5"), currency_digits: 2) == {:ok, "¥1.50"}

      stored = Money.new(:USD, "1.234", currency_digits: 3)
      assert Money.to_string(stored, currency_digits: 1) == {:ok, "$1.2"}
      assert Money.to_string(stored, currency_digits: :accounting) == {:ok, "$1.23"}
    end

    test "keeps the digits of an explicit number pattern" do
      money = Money.new(:JPY, "1.5")
      assert Money.to_string(money, format: "0.00", currency_digits: 0) == {:ok, "1.50"}
    end

    test "formats the digits Money.round/2 rounds to, for ties as well" do
      for code <- [:USD, :JPY, :KWD, :CHF],
          digits <- 0..5,
          amount <- ["0.5", "2.5", "1.25", "-1.235", "0.00005", "1234.56785"] do
        money = Money.new(code, amount)
        rounded = Money.round(money, currency_digits: digits)
        options = [locale: :en, currency_symbol: :none, currency_digits: digits]

        assert {:ok, formatted} = Money.to_string(money, options)
        assert Decimal.new(String.replace(formatted, ",", "")) == rounded.amount
      end
    end

    test "gives way to an explicit :fractional_digits or :max_fractional_digits" do
      money = Money.new(:USD, "1.2345", currency_digits: 3)

      assert Money.to_string(money, fractional_digits: 1) == {:ok, "$1.2"}
      assert Money.to_string(money, max_fractional_digits: 1) == {:ok, "$1.2"}
      assert Money.to_string(money, min_fractional_digits: 5) == {:ok, "$1.23450"}
      assert Money.to_string(money, fractional_digits: nil) == {:ok, "$1.234"}

      whole = Money.new(:USD, 5, currency_digits: 3)
      assert Money.to_string(whole, no_fraction_if_integer: true) == {:ok, "$5"}
    end

    test "returns an error for any other value, stored or given" do
      for value <- [:bogus, "iso", -1, 6144, 1.5] do
        stored = Money.new(:USD, "1.234", currency_digits: value)
        given = Money.to_string(Money.new(:USD, "1.234"), currency_digits: value)

        assert {:error, %Localize.InvalidValueError{value: ^value}} = Money.to_string(stored)
        assert {:error, %Localize.InvalidValueError{value: ^value}} = given
      end

      assert Money.to_string(Money.new(:DKK, "1.30"), currency_digits: :cash) ==
               {:ok, "DKK\u00A01.50"}
    end
  end

  test "that we use iso digits as default for to_integer_exp" do
    assert Money.to_integer_exp(Money.new(:COP, 1234)) == {:COP, 123_400, -2, Money.new(:COP, 0)}
  end

  test "that we can use accounting digits for to_integer_exp" do
    assert Money.to_integer_exp(Money.new(:COP, 1234), currency_digits: :accounting) ==
             {:COP, 1_234, 0, Money.new(:COP, 0)}
  end

  test "that to_integer_exp handles negative amounts" do
    assert Money.to_integer_exp(Money.new(:USD, -1234)) == {:USD, -123_400, -2, Money.new(:USD, 0)}
  end

  test "that to_integer_exp keeps every digit of an amount wider than 34 digits" do
    wide = %Money{
      currency: :USD,
      amount: Decimal.new(1, 10_000_046_511_627_906_976_744_186_046_511_628, -2)
    }

    assert {:USD, 10_000_046_511_627_906_976_744_186_046_511_628, -2, remainder} =
             Money.to_integer_exp(wide)

    assert Decimal.eq?(remainder.amount, 0)

    wider = %Money{currency: :USD, amount: Decimal.new(-1, Integer.pow(10, 43) + 125, -3)}
    expected = -(Integer.pow(10, 42) + 12)

    assert {:USD, ^expected, -2, remainder} = Money.to_integer_exp(wider)
    assert Decimal.eq?(remainder.amount, Decimal.new("-0.005"))
  end

  test "that normalize keeps every digit, whatever the caller's Decimal context" do
    task =
      Task.async(fn ->
        Decimal.Context.set(%Decimal.Context{precision: 5})
        wide = %Money{currency: :USD, amount: Decimal.new(-1, Integer.pow(10, 40) + 1_200, -2)}
        Money.normalize(wide)
      end)

    assert %Money{amount: %Decimal{sign: -1, coef: coef, exp: 0}} = Task.await(task)
    assert coef == Integer.pow(10, 38) + 12
  end

  test "that to_integer_exp does not follow the caller's Decimal context" do
    task =
      Task.async(fn ->
        Decimal.Context.set(%Decimal.Context{precision: 5})
        Money.to_integer_exp(Money.new(:USD, "1234567.891"))
      end)

    assert {:USD, 123_456_789, -2, remainder} = Task.await(task)
    assert Decimal.eq?(remainder.amount, Decimal.new("0.001"))
  end

  test "that to_integer_exp returns an error for NaN, Infinity and a value that is not a money" do
    nan = %Money{currency: :USD, amount: Decimal.new("NaN")}
    infinity = %Money{currency: :USD, amount: Decimal.new("Infinity")}

    assert {:error, {Money.InvalidAmountError, _}} = Money.to_integer_exp(nan)
    assert {:error, {Money.InvalidAmountError, _}} = Money.to_integer_exp(infinity)
    assert {:error, {Money.Invalid, _}} = Money.to_integer_exp(:USD)
    assert {:error, {ArgumentError, _}} = Money.to_integer_exp(Money.new(:USD, 1), :bogus)
  end

  property "to_integer_exp gives an integer and remainder that add up to the amount" do
    check all(
            sign <- StreamData.member_of([1, -1]),
            coef <- StreamData.integer(0..Integer.pow(10, 45)),
            exp <- StreamData.integer(-8..4),
            digits <- StreamData.integer(0..6)
          ) do
      money = %Money{currency: :USD, amount: Decimal.new(sign, coef, exp)}

      assert {:USD, integer, exponent, remainder} =
               Money.to_integer_exp(money, currency_digits: digits)

      %Decimal{sign: remainder_sign, coef: remainder_coef, exp: remainder_exp} = remainder.amount
      lowest = Enum.min([exp, exponent, remainder_exp])
      amount_units = sign * coef * Integer.pow(10, exp - lowest)
      integer_units = integer * Integer.pow(10, exponent - lowest)
      remainder_units = remainder_sign * remainder_coef * Integer.pow(10, remainder_exp - lowest)

      assert exponent == -digits
      assert integer_units + remainder_units == amount_units
      assert 2 * abs(remainder_units) <= Integer.pow(10, exponent - lowest)
    end
  end

  test "json encoding for Jason" do
    assert :json.encode(
             Money.new("0.0020", :USD) == {:ok, "{\"currency\":\"USD\",\"amount\":\"0.0020\"}"}
           )
  end

  test "that format options propagate through operations" do
    format_options = [fractional_digits: 4]
    money = Money.new!(:USD, 100)
    money_with_options = Money.new!(:USD, 100, format_options)

    assert Money.add!(money, money_with_options).format_options == format_options
    assert Money.sub!(money, money_with_options).format_options == format_options
    assert Money.mult!(money_with_options, 3).format_options == format_options
    assert Money.div!(money_with_options, 3).format_options == format_options
  end

  test "check if Money is positive" do
    assert Money.positive?(Money.new(:USD, 1))

    refute Money.positive?(Money.new(:USD, 0))
    refute Money.positive?(Money.new(:USD, -1))
  end

  test "check if Money is negative" do
    assert Money.negative?(Money.new(:USD, -1))

    refute Money.negative?(Money.new(:USD, 0))
    refute Money.negative?(Money.new(:USD, 1))
  end

  test "check if Money is zero" do
    assert Money.zero?(Money.new(:USD, 0))

    refute Money.zero?(Money.new(:USD, 1))
    refute Money.zero?(Money.new(:USD, -1))
  end

  test "from_integer/3" do
    assert Money.from_integer(100, :USD, fractional_digits: 1) == Money.new(:USD, "10.0")
    assert Money.from_integer(100, :USD, fractional_digits: 0) == Money.new(:USD, "100")
    assert Money.from_integer(100, :USD, fractional_digits: :iso) == Money.new(:USD, "1.00")
    assert Money.from_integer(100, :USD, fractional_digits: :cash) == Money.new(:USD, "1.00")
    assert Money.from_integer(100, :USD, fractional_digits: :accounting) == Money.new(:USD, "1.00")

    assert Money.from_integer(100, :USD, fractional_digits: :rubbish) ==
             {:error,
              {Money.InvalidDigitsError,
               "Unknown or invalid :currency_digits option, found: :rubbish"}}

    assert Money.from_integer(1234, :BGN) == Money.new(:BGN, "12.34")
  end

  # Before 6.3.0 these read as the wrong amount: the locale's grouping
  # separator was deleted wherever it stood, so "0.5" in `de` was 5.
  test "new/3 refuses a string amount whose separators the locale does not write" do
    for {amount, locale} <- [
          {"0.5", "de"},
          {"1.5", "de"},
          {".5", "de"},
          {"-.5", "de"},
          {"0.000001", "de"},
          {"1234.56", "de"},
          {"1.5E-2", "de"},
          {"1.2.3", "de"},
          {"1,234.56", "de"},
          {"0,5", "en"},
          {"1234,56", "en"},
          {"1,2,3", "en"},
          {"1.234,56", "en"},
          {"1 2", "en"},
          {"1 234,56", "de"},
          {"1.23", "de"},
          {"1,23", "en"}
        ] do
      assert Money.new(:EUR, amount, locale: locale) ==
               {:error, {Money.Invalid, "Unable to create money from :EUR and #{inspect(amount)}"}},
             "#{locale} #{inspect(amount)}"
    end
  end

  if Version.compare(System.version(), "1.18.0") in [:gt, :eq] do
    test "new/3 with separators specified" do
      assert Money.new(:USD, "30,000", locale: :en_ZA, separators: :us) == Money.new(:USD, "30000")

      assert Money.parse("US$30\u00A0000,00", locale: :en_ZA, separators: :us) ==
               {:error, {Money.Invalid, "Unable to create money from :USD and \"30\\u00A0000,00\""}}
    end
  end
end
