defmodule Money.ArithmeticTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  doctest Money.Arithmetic

  # A context wide enough that Decimal's add, sub and mult are exact for
  # every pair the generator makes.
  @exact_context %Decimal.Context{precision: 300, rounding: :half_even}

  defp decimal do
    gen all(
          sign <- member_of([1, -1]),
          digits <- integer(1..40),
          coef <- integer(0..(Integer.pow(10, digits) - 1)),
          exp <- integer(-20..20)
        ) do
      Decimal.new(sign, coef, exp)
    end
  end

  defp in_context(context, function) do
    task =
      Task.async(fn ->
        Decimal.Context.set(context)
        function.()
      end)

    Task.await(task)
  end

  property "add/2, sub/2 and mult/2 are exact" do
    check all(left <- decimal(), right <- decimal(), max_runs: 2_000) do
      expected =
        in_context(@exact_context, fn ->
          {Decimal.add(left, right), Decimal.sub(left, right), Decimal.mult(left, right)}
        end)

      assert {
               Money.Arithmetic.add(left, right),
               Money.Arithmetic.sub(left, right),
               Money.Arithmetic.mult(left, right)
             } == {{:ok, elem(expected, 0)}, {:ok, elem(expected, 1)}, {:ok, elem(expected, 2)}}
    end
  end

  # Money rounds with banker's rounding, not Decimal's default `:half_up`.
  # The quotient is checked against the exact one, since Decimal 3.1's
  # `Decimal.div/2` can round the 34th digit the wrong way (9.555...E+48
  # divided by 834.07...). Where Decimal's quotient is correctly rounded,
  # Money's is the same decimal, exponent included.
  property "div/2 rounds the exact quotient to 34 digits with :half_even" do
    check all(dividend <- decimal(), divisor <- decimal(), divisor.coef != 0, max_runs: 2_000) do
      context = %Decimal.Context{rounding: :half_even}
      expected = in_context(context, fn -> Decimal.div(dividend, divisor) end)
      assert {:ok, quotient} = Money.Arithmetic.div(dividend, divisor)
      assert correctly_rounded?(quotient, dividend, divisor)
      assert quotient == expected or not correctly_rounded?(expected, dividend, divisor)
    end
  end

  # Decimal 3.1.2 gives 1.145657512455020932190510698357804E+46, which is
  # 0.53 of a unit from the exact quotient; this is 0.47 of a unit.
  test "div/2 rounds the last digit correctly where Decimal 3.1 does not" do
    dividend = Decimal.new(1, 955_568_511_503_225_810_378_638_057_708_541_767_997, 10)
    divisor = Decimal.new(1, 834_078_685_047_458_188, -15)

    assert Money.Arithmetic.div(dividend, divisor) ==
             {:ok, Decimal.new(1, 1_145_657_512_455_020_932_190_510_698_357_805, 13)}
  end

  # The decimal is the exact quotient rounded to 34 digits with
  # banker's rounding: it has the quotient's sign, at most 34 digits and
  # fewer only when exact, and it is at most half a unit in its last
  # digit from the exact quotient, with a tie on an even digit.
  defp correctly_rounded?(decimal, dividend, divisor) do
    %Decimal{sign: sign, coef: coef} = decimal
    {error, unit} = error_and_unit(decimal, dividend, divisor)

    (coef == 0 or sign == dividend.sign * divisor.sign) and
      coef < Integer.pow(10, 34) and (coef >= Integer.pow(10, 33) or error == 0) and
      (2 * error < unit or (2 * error == unit and rem(coef, 2) == 0))
  end

  # |quotient × divisor − dividend| and one unit of the quotient's last
  # digit times the divisor, as integers at the lower exponent.
  defp error_and_unit(%Decimal{sign: sign, coef: coef, exp: exp}, dividend, divisor) do
    lowest = min(exp + divisor.exp, dividend.exp)
    scale = Integer.pow(10, exp + divisor.exp - lowest)
    product = sign * divisor.sign * coef * divisor.coef * scale
    exact = dividend.sign * dividend.coef * Integer.pow(10, dividend.exp - lowest)

    {abs(product - exact), divisor.coef * scale}
  end

  test "the results do not depend on the caller's Decimal context" do
    context = %Decimal.Context{precision: 3, rounding: :down, traps: [:inexact, :rounded]}

    results =
      in_context(context, fn ->
        {Money.Arithmetic.add(Decimal.new("1234.56"), Decimal.new("0.01")),
         Money.Arithmetic.mult(Decimal.new("1234.56"), Decimal.new("3")),
         Money.Arithmetic.div(Decimal.new("2"), Decimal.new("3"))}
      end)

    assert results ==
             {{:ok, Decimal.new("1234.57")}, {:ok, Decimal.new("3703.68")},
              {:ok, Decimal.new("0.6666666666666666666666666666666667")}}
  end

  # A 35-digit exact quotient ending in 5 is a tie at 34 digits, which
  # banker's rounding settles on the even digit.
  test "div/2 rounds a tie to even" do
    assert Money.Arithmetic.div(
             Decimal.new(1, 12_345_678_901_234_567_890_123_456_789_012_345, 0),
             Decimal.new(1)
           ) ==
             {:ok, Decimal.new("1.234567890123456789012345678901234E+34")}

    assert Money.Arithmetic.div(
             Decimal.new(1, 12_345_678_901_234_567_890_123_456_789_012_335, 0),
             Decimal.new(1)
           ) ==
             {:ok, Decimal.new("1.234567890123456789012345678901234E+34")}

    assert Money.Arithmetic.div(
             Decimal.new(-1, 12_345_678_901_234_567_890_123_456_789_012_355, 0),
             Decimal.new(1)
           ) ==
             {:ok, Decimal.new("-1.234567890123456789012345678901236E+34")}
  end

  test "keeps every digit of wide amounts" do
    wide = Decimal.new(1, Integer.pow(10, 40) + 1, -2)

    assert Money.Arithmetic.add(wide, wide) ==
             {:ok, Decimal.new(1, 2 * (Integer.pow(10, 40) + 1), -2)}

    assert Money.Arithmetic.mult(wide, wide) ==
             {:ok, Decimal.new(1, (Integer.pow(10, 40) + 1) ** 2, -4)}
  end

  test "zero signs follow Decimal" do
    assert Money.Arithmetic.add(Decimal.new("-0"), Decimal.new("-0.0")) ==
             {:ok, Decimal.new("-0.0")}

    assert Money.Arithmetic.add(Decimal.new("-1"), Decimal.new("1")) == {:ok, Decimal.new("0")}
    assert Money.Arithmetic.sub(Decimal.new("-0"), Decimal.new("0")) == {:ok, Decimal.new("-0")}
    assert Money.Arithmetic.mult(Decimal.new("-0"), Decimal.new("2")) == {:ok, Decimal.new("-0")}

    assert Money.Arithmetic.div(Decimal.new("0.00"), Decimal.new("-7")) ==
             {:ok, Decimal.new("-0.00")}
  end

  test "returns an error for an exponent out of range" do
    for operation <- [:add, :sub, :mult, :div] do
      assert apply(Money.Arithmetic, operation, [Decimal.new(1, 1, 6145), Decimal.new(1)]) ==
               {:error, :exponent_out_of_range}

      assert apply(Money.Arithmetic, operation, [Decimal.new(1), Decimal.new(1, 1, -6177)]) ==
               {:error, :exponent_out_of_range}
    end

    assert Money.Arithmetic.mult(Decimal.new(1, 1, 6000), Decimal.new(1, 1, 1000)) ==
             {:error, :exponent_out_of_range}

    assert Money.Arithmetic.div(Decimal.new(1, 1, -6000), Decimal.new(1, 1, 1000)) ==
             {:error, :exponent_out_of_range}
  end

  test "returns an error for an argument that is not finite" do
    for operation <- [:add, :sub, :mult, :div], value <- ["NaN", "Infinity", "-Infinity"] do
      assert apply(Money.Arithmetic, operation, [Decimal.new(value), Decimal.new(1)]) ==
               {:error, :not_finite}

      assert apply(Money.Arithmetic, operation, [Decimal.new(1), Decimal.new(value)]) ==
               {:error, :not_finite}
    end
  end

  test "div/2 returns an error for a zero divisor" do
    for divisor <- ["0", "-0.00"] do
      assert Money.Arithmetic.div(Decimal.new(1), Decimal.new(divisor)) ==
               {:error, :division_by_zero}
    end
  end

  test "add_money/2 and sub_money/2 refuse two currencies and return errors as data" do
    usd = Money.new(:USD, "1.25")
    cad = Money.new(:CAD, "0.50")

    assert Money.Arithmetic.add_money(usd, cad) == {:error, {:different_currencies, :USD, :CAD}}
    assert Money.Arithmetic.sub_money(cad, usd) == {:error, {:different_currencies, :CAD, :USD}}

    assert Money.Arithmetic.add_money(usd, %Money{currency: :USD, amount: 1}) ==
             {:error, :invalid_amount}

    assert Money.Arithmetic.add_money(usd, :not_money) == {:error, :not_money}

    assert Money.Arithmetic.sub_money(usd, %Money{currency: :USD, amount: Decimal.new("NaN")}) ==
             {:error, :special_amount}
  end

  test "add_money/2 and sub_money/2 are exact and keep the second money's format options" do
    left = Money.new(:USD, "1.25")
    %Money{} = right = Money.new(:USD, "0.5", fractional_digits: 4)

    assert Money.Arithmetic.add_money(left, right) ==
             {:ok, %Money{right | amount: Decimal.new("1.75")}}

    assert Money.Arithmetic.sub_money(left, right) ==
             {:ok, %Money{right | amount: Decimal.new("0.75")}}
  end

  test "compare/2 orders decimals as Decimal.compare/2 does" do
    values = ["-12.5", "-1", "-0.010", "-0", "0", "0.00", "0.01", "1", "1.000", "12.50", "1E+3"]

    for left <- values, right <- values do
      left = Decimal.new(left)
      right = Decimal.new(right)
      assert Money.Arithmetic.compare(left, right) == {:ok, Decimal.compare(left, right)}
    end
  end

  test "compare/2 returns an error for an argument that is not finite or out of range" do
    assert Money.Arithmetic.compare(Decimal.new("NaN"), Decimal.new(1)) == {:error, :not_finite}
    assert Money.Arithmetic.compare(Decimal.new(1), Decimal.new("-Inf")) == {:error, :not_finite}

    assert Money.Arithmetic.compare(%Decimal{sign: 1, coef: 1, exp: 6145}, Decimal.new(1)) ==
             {:error, :exponent_out_of_range}
  end

  test "compare_money/2 refuses two currencies and returns errors as data" do
    usd = Money.new(:USD, "1.25")
    cad = Money.new(:CAD, "0.50")

    assert Money.Arithmetic.compare_money(usd, cad) == {:error, {:different_currencies, :USD, :CAD}}
    assert Money.Arithmetic.compare_money(usd, Money.new(:USD, "1.250")) == {:ok, :eq}
    assert Money.Arithmetic.compare_money(usd, Money.new(:USD, "-3")) == {:ok, :gt}

    assert Money.Arithmetic.compare_money(usd, %Money{currency: :USD, amount: 1}) ==
             {:error, :invalid_amount}

    assert Money.Arithmetic.compare_money(:not_money, usd) == {:error, :not_money}

    assert Money.Arithmetic.compare_money(usd, %Money{currency: :USD, amount: Decimal.new("NaN")}) ==
             {:error, :special_amount}
  end

  test "sum_money/1 adds one currency exactly and returns errors as data" do
    first = Money.new(:USD, "1.25")
    second = Money.new(:USD, "-0.5", fractional_digits: 4)

    assert Money.Arithmetic.sum_money([first, second, Money.new(:USD, "0.125")]) ==
             {:ok, %Money{currency: :USD, amount: Decimal.new("0.875")}}

    assert Money.Arithmetic.sum_money([first, second]) ==
             {:ok, %Money{second | amount: Decimal.new("0.75")}}

    assert Money.Arithmetic.sum_money([first]) == {:ok, first}
    assert Money.Arithmetic.sum_money([]) == {:error, :empty}
    assert Money.Arithmetic.sum_money(:not_a_list) == {:error, :not_money}
    assert Money.Arithmetic.sum_money([first, 3]) == {:error, :not_money}
    assert Money.Arithmetic.sum_money([first | first]) == {:error, :not_money}

    assert Money.Arithmetic.sum_money([first, first, Money.new(:CAD, 1), first]) ==
             {:error, {:different_currencies, :USD, :CAD}}
  end

  test "convert/3 and cross_rate/2 refuse rates that are not positive finite decimals" do
    one = Decimal.new(1)

    for rate <- [
          Decimal.new(0),
          Decimal.new(-1),
          Decimal.new("NaN"),
          Decimal.new("Infinity"),
          1,
          nil
        ] do
      assert Money.Arithmetic.convert(one, rate, one) == {:error, :invalid_rate}
      assert Money.Arithmetic.convert(one, one, rate) == {:error, :invalid_rate}
      assert Money.Arithmetic.cross_rate(rate, one) == {:error, :invalid_rate}
      assert Money.Arithmetic.cross_rate(one, rate) == {:error, :invalid_rate}
      refute Money.Arithmetic.rate?(rate)
    end

    assert Money.Arithmetic.convert(Decimal.new("NaN"), one, one) == {:error, :not_finite}

    assert Money.Arithmetic.convert(one, one, Decimal.new(1, 1, 6144)) ==
             {:ok, Decimal.new(1, 1, 6144)}

    assert Money.Arithmetic.convert(Decimal.new(1, 1, 1), one, Decimal.new(1, 1, 6144)) ==
             {:error, :exponent_out_of_range}
  end
end
