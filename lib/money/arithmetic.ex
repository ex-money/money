defmodule Money.Arithmetic do
  @moduledoc """
  Decimal arithmetic for `Money` that does not depend on the caller's
  `Decimal.Context`.

  `add/2`, `sub/2` and `mult/2` are exact: they work on the integer
  coefficients and exponents of their arguments, so no digit is ever
  lost, whatever the precision of the amounts. `div/2` cannot always be
  exact, so it rounds its quotient to 34 significant digits, the
  precision of Decimal's default context, with banker's rounding
  (`:half_even`), Money's default rounding mode. It gives the same
  result as `Decimal.div/2` in a default context whose rounding is
  `:half_even`.

  The functions take finite `t:Decimal.t/0` values, whose exponents lie
  between -6176 and 6144 (the bounds of Decimal's default context), and
  return `{:ok, decimal}` or `{:error, reason}` with an atom reason.
  `Money.add/2`, `Money.sub/2`, `Money.mult/2` and `Money.div/2` call
  them and turn the reasons into messages.

  Being pure functions of their arguments, they are also what the Lynx
  laws in `laws/` state properties of.

  """

  # `convert/3` and `cross_rate/2` call this module's `div/2`.
  import Kernel, except: [div: 2]

  # Decimal's default context: 34 digits, exponents from etiny (-6176)
  # to emax (6144). A quotient is rounded with banker's rounding, Money's
  # default, not Decimal's `:half_up`.
  @precision 34
  @minimum_exponent -6176
  @maximum_exponent 6144

  @typedoc "The reason an operation returns an error."
  @type reason :: :not_finite | :exponent_out_of_range | :division_by_zero

  @typedoc "The reason `convert/3` or `cross_rate/2` returns an error."
  @type conversion_reason :: reason() | :invalid_rate

  @typedoc """
  The reason `add_money/2`, `sub_money/2`, `compare_money/2` or
  `sum_money/1` returns an error.
  """
  @type money_reason ::
          reason()
          | :special_amount
          | :invalid_amount
          | :not_money
          | {:different_currencies, term(), term()}

  @doc """
  Adds two decimals exactly.

  ### Arguments

  * `left` and `right` are finite `t:Decimal.t/0` values.

  ### Returns

  * `{:ok, sum}` where `sum` has the smaller of the two exponents, or

  * `{:error, reason}` if an argument is not finite or an exponent is
    out of range.

  ### Example

      iex> Money.Arithmetic.add(Decimal.new("1.25"), Decimal.new("-0.5"))
      {:ok, Decimal.new("0.75")}

  """
  @spec add(Decimal.t(), Decimal.t()) :: {:ok, Decimal.t()} | {:error, reason()}
  def add(
        %Decimal{sign: left_sign, exp: left_exp} = left,
        %Decimal{sign: right_sign, exp: right_exp} = right
      ) do
    with :ok <- check_operand(left),
         :ok <- check_operand(right) do
      exp = Kernel.min(left_exp, right_exp)
      sum = signed_coef(left, exp) + signed_coef(right, exp)
      {:ok, %Decimal{sign: sum_sign(sum, left_sign, right_sign), coef: abs(sum), exp: exp}}
    end
  end

  @doc """
  Subtracts one decimal from another exactly.

  ### Arguments

  * `left` and `right` are finite `t:Decimal.t/0` values.

  ### Returns

  * `{:ok, difference}` where `difference` has the smaller of the two
    exponents, or

  * `{:error, reason}` if an argument is not finite or an exponent is
    out of range.

  ### Example

      iex> Money.Arithmetic.sub(Decimal.new("1.25"), Decimal.new("0.5"))
      {:ok, Decimal.new("0.75")}

  """
  @spec sub(Decimal.t(), Decimal.t()) :: {:ok, Decimal.t()} | {:error, reason()}
  def sub(%Decimal{} = left, %Decimal{sign: sign, coef: coef, exp: exp}) do
    add(left, %Decimal{sign: -sign, coef: coef, exp: exp})
  end

  @doc false
  # Adds two monies of one currency exactly. Two currencies are always
  # refused (A2). An amount that is NaN or infinite gives
  # `:special_amount`, which `Money.add/2` adds with Decimal, and errors
  # are data, which `Money.add/2` turns into messages.
  @spec add_money(term(), term()) :: {:ok, Money.t()} | {:error, money_reason()}
  def add_money(left, right) do
    with {:ok, {currency, left_amount, right_amount, format_options}} <-
           money_operands(left, right),
         {:ok, sum} <- add(left_amount, right_amount) do
      {:ok, %Money{currency: currency, amount: sum, format_options: format_options}}
    end
  end

  @doc false
  # Subtracts one money from another of the same currency exactly, as
  # `add_money/2` adds.
  @spec sub_money(term(), term()) :: {:ok, Money.t()} | {:error, money_reason()}
  def sub_money(left, right) do
    with {:ok, {currency, left_amount, right_amount, format_options}} <-
           money_operands(left, right),
         {:ok, difference} <- sub(left_amount, right_amount) do
      {:ok, %Money{currency: currency, amount: difference, format_options: format_options}}
    end
  end

  @doc false
  # Adds a list of monies of one currency exactly, from the first, as
  # `add_money/2` adds two. A money of another currency is always refused
  # (M2), the first error stops the sum, and an empty list, or a list that
  # does not start with a money, is refused. A single money is returned as
  # it is.
  @spec sum_money(term()) :: {:ok, Money.t()} | {:error, money_reason() | :empty}
  def sum_money([%Money{} = first | rest]) do
    sum_monies(rest, first)
  end

  def sum_money([]) do
    {:error, :empty}
  end

  def sum_money(_monies) do
    {:error, :not_money}
  end

  @doc false
  # Negates a money exactly: the amount's sign is flipped and its
  # coefficient and exponent kept, so no digit is lost and the caller's
  # `Decimal.Context` plays no part. A zero is positive and a NaN is kept,
  # as `Decimal.negate/1` gives them.
  @spec negate_money(term()) :: {:ok, Money.t()} | {:error, :invalid_amount | :not_money}
  def negate_money(%Money{currency: currency, amount: amount, format_options: options}) do
    with {:ok, negated} <- negated(amount) do
      {:ok, %Money{currency: currency, amount: negated, format_options: options}}
    end
  end

  def negate_money(_money) do
    {:error, :not_money}
  end

  @doc false
  # The absolute value of a money, exactly, as `negate_money/1` negates.
  @spec abs_money(term()) :: {:ok, Money.t()} | {:error, :invalid_amount | :not_money}
  def abs_money(%Money{currency: currency, amount: amount, format_options: options}) do
    with {:ok, absolute} <- absolute(amount) do
      {:ok, %Money{currency: currency, amount: absolute, format_options: options}}
    end
  end

  def abs_money(_money) do
    {:error, :not_money}
  end

  @doc """
  Compares two decimals exactly.

  ### Arguments

  * `left` and `right` are finite `t:Decimal.t/0` values.

  ### Returns

  * `{:ok, order}` where `order` is `:lt`, `:eq` or `:gt` as `left` is
    less than, equal to or greater than `right`, or

  * `{:error, reason}` if an argument is not finite or an exponent is
    out of range.

  ### Examples

      iex> Money.Arithmetic.compare(Decimal.new("1.50"), Decimal.new("1.5"))
      {:ok, :eq}

      iex> Money.Arithmetic.compare(Decimal.new("-2"), Decimal.new("0.01"))
      {:ok, :lt}

  """
  @spec compare(Decimal.t(), Decimal.t()) :: {:ok, :lt | :eq | :gt} | {:error, reason()}
  def compare(%Decimal{exp: left_exp} = left, %Decimal{exp: right_exp} = right) do
    with :ok <- check_operand(left),
         :ok <- check_operand(right) do
      exp = Kernel.min(left_exp, right_exp)
      {:ok, order(signed_coef(left, exp), signed_coef(right, exp))}
    end
  end

  @doc false
  # Compares two monies of one currency exactly. Two currencies are
  # always refused (C1), and errors are data, which `Money.compare/2`
  # turns into messages.
  @spec compare_money(term(), term()) ::
          {:ok, :lt | :eq | :gt}
          | {:error,
             :not_finite
             | :exponent_out_of_range
             | :special_amount
             | :invalid_amount
             | :not_money
             | {:different_currencies, term(), term()}}
  def compare_money(left, right) do
    with {:ok, {_currency, left_amount, right_amount, _format_options}} <-
           money_operands(left, right) do
      compare(left_amount, right_amount)
    end
  end

  @doc """
  Multiplies two decimals exactly.

  ### Arguments

  * `left` and `right` are finite `t:Decimal.t/0` values.

  ### Returns

  * `{:ok, product}` where `product`'s exponent is the sum of the two
    exponents, or

  * `{:error, reason}` if an argument is not finite or an exponent,
    of an argument or of the product, is out of range.

  ### Example

      iex> Money.Arithmetic.mult(Decimal.new("1.25"), Decimal.new("0.5"))
      {:ok, Decimal.new("0.625")}

  """
  @spec mult(Decimal.t(), Decimal.t()) :: {:ok, Decimal.t()} | {:error, reason()}
  def mult(
        %Decimal{sign: left_sign, coef: left_coef, exp: left_exp} = left,
        %Decimal{sign: right_sign, coef: right_coef, exp: right_exp} = right
      ) do
    with :ok <- check_operand(left),
         :ok <- check_operand(right) do
      result(left_sign * right_sign, left_coef * right_coef, left_exp + right_exp)
    end
  end

  @doc """
  Divides one decimal by another, rounding the quotient to 34
  significant digits with banker's rounding (`:half_even`).

  An exact quotient of at most 34 digits is returned exactly, with the
  exponent nearest to the difference of the two exponents that holds
  it, as in `Decimal.div/2`.

  ### Arguments

  * `dividend` and `divisor` are finite `t:Decimal.t/0` values, and
    `divisor` is not zero.

  ### Returns

  * `{:ok, quotient}`, or

  * `{:error, reason}` if an argument is not finite, `divisor` is zero,
    or an exponent, of an argument or of the quotient, is out of range.

  ### Examples

      iex> Money.Arithmetic.div(Decimal.new("200"), Decimal.new("2"))
      {:ok, Decimal.new("100")}

      iex> Money.Arithmetic.div(Decimal.new("2"), Decimal.new("3"))
      {:ok, Decimal.new("0.6666666666666666666666666666666667")}

  """
  @spec div(Decimal.t(), Decimal.t()) :: {:ok, Decimal.t()} | {:error, reason()}
  def div(
        %Decimal{sign: dividend_sign, coef: dividend_coef, exp: dividend_exp} = dividend,
        %Decimal{sign: divisor_sign, coef: divisor_coef, exp: divisor_exp} = divisor
      ) do
    with :ok <- check_operand(dividend),
         :ok <- check_operand(divisor),
         :ok <- check_divisor(divisor) do
      sign = dividend_sign * divisor_sign
      quotient(sign, dividend_coef, divisor_coef, dividend_exp - divisor_exp)
    end
  end

  @doc """
  Converts an amount from one currency to another with their exchange
  rates against a common base currency.

  The amount is multiplied by the target rate exactly and the product
  divided by the source rate with `div/2`, so the result is rounded once,
  to 34 significant digits with banker's rounding.

  ### Arguments

  * `amount` is a finite `t:Decimal.t/0`.

  * `from_rate` and `to_rate` are the exchange rates of the source and
    target currencies, positive finite `t:Decimal.t/0` values.

  ### Returns

  * `{:ok, converted}`, or

  * `{:error, :invalid_rate}` if a rate is not a positive finite
    decimal, or

  * `{:error, reason}` if the amount is not finite or an exponent is out
    of range.

  ### Example

      iex> Money.Arithmetic.convert(Decimal.new("100"), Decimal.new("1"), Decimal.new("0.9"))
      {:ok, Decimal.new("90.0")}

  """
  @spec convert(Decimal.t(), Decimal.t(), Decimal.t()) ::
          {:ok, Decimal.t()} | {:error, conversion_reason()}
  def convert(amount, from_rate, to_rate) do
    with :ok <- check_rate(from_rate),
         :ok <- check_rate(to_rate),
         {:ok, product} <- mult(amount, to_rate) do
      div(product, from_rate)
    end
  end

  @doc """
  Returns the rate that converts an amount from one currency to another:
  the target rate divided by the source rate, with `div/2`.

  ### Arguments

  * `from_rate` and `to_rate` are the exchange rates of the source and
    target currencies, positive finite `t:Decimal.t/0` values.

  ### Returns

  * `{:ok, rate}`, or

  * `{:error, :invalid_rate}` if a rate is not a positive finite
    decimal, or

  * `{:error, reason}` if an exponent is out of range.

  ### Example

      iex> Money.Arithmetic.cross_rate(Decimal.new("2"), Decimal.new("3"))
      {:ok, Decimal.new("1.5")}

  """
  @spec cross_rate(Decimal.t(), Decimal.t()) ::
          {:ok, Decimal.t()} | {:error, conversion_reason()}
  def cross_rate(from_rate, to_rate) do
    with :ok <- check_rate(from_rate),
         :ok <- check_rate(to_rate) do
      div(to_rate, from_rate)
    end
  end

  @doc false
  # An exchange rate is a positive finite decimal. A zero, negative, NaN
  # or infinite rate would convert every amount to zero, to the other
  # sign or to NaN.
  @spec rate?(term()) :: boolean()
  def rate?(%Decimal{sign: 1, coef: coef, exp: exp})
      when is_integer(coef) and coef > 0 and is_integer(exp) do
    true
  end

  def rate?(_rate) do
    false
  end

  @doc """
  Removes the trailing zeros of a decimal's coefficient exactly.

  Unlike `Decimal.normalize/1` it never rounds the coefficient to the
  precision of the caller's `Decimal.Context`, so no digit is lost.

  ### Arguments

  * `decimal` is any `t:Decimal.t/0`.

  ### Returns

  * the decimal with no trailing zeros in its coefficient. A zero has
    exponent 0, and NaN and ±Infinity are returned unchanged.

  ### Examples

      iex> Money.Arithmetic.normalize(Decimal.new("42.00"))
      Decimal.new("42")

      iex> Money.Arithmetic.normalize(Decimal.new("-0.000"))
      Decimal.new("-0")

  """
  @spec normalize(Decimal.t()) :: Decimal.t()
  def normalize(%Decimal{coef: 0} = decimal) do
    %{decimal | exp: 0}
  end

  def normalize(%Decimal{coef: coef, exp: exp} = decimal) when is_integer(coef) do
    zeros = trailing_zeros(coef, 0)
    %{decimal | coef: Kernel.div(coef, Integer.pow(10, zeros)), exp: exp + zeros}
  end

  def normalize(%Decimal{} = decimal) do
    decimal
  end

  defp check_divisor(%Decimal{coef: 0}) do
    {:error, :division_by_zero}
  end

  defp check_divisor(_divisor) do
    :ok
  end

  defp quotient(sign, 0, _divisor_coef, ideal_exp) do
    result(sign, 0, ideal_exp)
  end

  # As `Decimal.div/2`: scale the dividend to between one and ten times
  # the divisor, take `@precision + 1` quotient digits, strip the
  # trailing zeros of an exact quotient but never past the ideal
  # exponent, then round to `@precision` digits. A nonzero remainder
  # means the quotient lies beyond its last digit, so a dropped 5 is
  # above a tie, not on one.
  defp quotient(sign, dividend_coef, divisor_coef, ideal_exp) do
    {dividend_coef, divisor_coef, adjust} = align(dividend_coef, divisor_coef)
    scaled = dividend_coef * Integer.pow(10, @precision)
    digits = Kernel.div(scaled, divisor_coef)
    remainder = rem(scaled, divisor_coef)
    {coef, shift} = exact_digits(digits, remainder, adjust + @precision)
    {coef, exp} = round_to_precision(coef, ideal_exp - shift, remainder != 0)

    result(sign, coef, exp)
  end

  defp align(dividend_coef, divisor_coef) do
    shift = digit_count(divisor_coef) - digit_count(dividend_coef)

    {dividend_coef, divisor_coef} =
      if shift >= 0 do
        {dividend_coef * Integer.pow(10, shift), divisor_coef}
      else
        {dividend_coef, divisor_coef * Integer.pow(10, -shift)}
      end

    if dividend_coef < divisor_coef do
      {dividend_coef * 10, divisor_coef, shift + 1}
    else
      {dividend_coef, divisor_coef, shift}
    end
  end

  defp exact_digits(digits, remainder, shift) when remainder != 0 or shift < 0 do
    {digits, shift}
  end

  defp exact_digits(digits, _remainder, shift) do
    strip = Kernel.min(trailing_zeros(digits, 0), shift)
    {Kernel.div(digits, Integer.pow(10, strip)), shift - strip}
  end

  defp round_to_precision(coef, exp, beyond?) do
    drop = digit_count(coef) - @precision

    if drop > 0 do
      round_half_even(coef, exp, drop, beyond?)
    else
      {coef, exp}
    end
  end

  defp round_half_even(coef, exp, drop, beyond?) do
    unit = Integer.pow(10, drop)
    kept = Kernel.div(coef, unit)
    kept = kept + half_even_increment(2 * rem(coef, unit), unit, beyond?, kept)

    if kept == Integer.pow(10, @precision) do
      {Kernel.div(kept, 10), exp + drop + 1}
    else
      {kept, exp + drop}
    end
  end

  # Twice the dropped digits against the unit decides; on a tie, a
  # quotient beyond its digits rounds up and an exact one to even.
  defp half_even_increment(twice, unit, _beyond?, _kept) when twice > unit do
    1
  end

  defp half_even_increment(twice, unit, _beyond?, _kept) when twice < unit do
    0
  end

  defp half_even_increment(_twice, _unit, true, _kept) do
    1
  end

  defp half_even_increment(_twice, _unit, false, kept) do
    rem(kept, 2)
  end

  @doc false
  # The number of trailing zeros of a non-negative integer, counted onto
  # `count`.
  @spec trailing_zeros(non_neg_integer(), non_neg_integer()) :: non_neg_integer()
  def trailing_zeros(integer, count) when integer > 0 and rem(integer, 10) == 0 do
    trailing_zeros(Kernel.div(integer, 10), count + 1)
  end

  def trailing_zeros(_integer, count) do
    count
  end

  defp digit_count(integer) do
    length(Integer.digits(integer))
  end

  defp sum_monies([money | rest], total) do
    with {:ok, total} <- add_money(total, money) do
      sum_monies(rest, total)
    end
  end

  defp sum_monies([], total) do
    {:ok, total}
  end

  defp sum_monies(_tail, _total) do
    {:error, :not_money}
  end

  # The currency and the amounts of two monies, and the format options of
  # the second, which the result keeps. Two currencies are refused first,
  # whatever the amounts.
  defp money_operands(%Money{currency: left}, %Money{currency: right}) when left != right do
    {:error, {:different_currencies, left, right}}
  end

  defp money_operands(
         %Money{currency: currency, amount: %Decimal{coef: left_coef} = left},
         %Money{
           currency: currency,
           amount: %Decimal{coef: right_coef} = right,
           format_options: format_options
         }
       )
       when is_integer(left_coef) and is_integer(right_coef) do
    {:ok, {currency, left, right, format_options}}
  end

  defp money_operands(
         %Money{currency: currency, amount: %Decimal{}},
         %Money{currency: currency, amount: %Decimal{}}
       ) do
    {:error, :special_amount}
  end

  defp money_operands(%Money{}, %Money{}) do
    {:error, :invalid_amount}
  end

  defp money_operands(_left, _right) do
    {:error, :not_money}
  end

  defp negated(%Decimal{sign: sign, coef: :NaN, exp: exp}) when sign in [1, -1] do
    {:ok, %Decimal{sign: sign, coef: :NaN, exp: exp}}
  end

  defp negated(%Decimal{sign: sign, coef: 0, exp: exp}) when sign in [1, -1] and is_integer(exp) do
    {:ok, %Decimal{sign: 1, coef: 0, exp: exp}}
  end

  defp negated(%Decimal{sign: sign, coef: coef, exp: exp})
       when sign in [1, -1] and ((is_integer(coef) and coef > 0) or coef == :inf) and
              is_integer(exp) do
    {:ok, %Decimal{sign: -sign, coef: coef, exp: exp}}
  end

  defp negated(_amount) do
    {:error, :invalid_amount}
  end

  defp absolute(%Decimal{sign: sign, coef: :NaN, exp: exp}) when sign in [1, -1] do
    {:ok, %Decimal{sign: sign, coef: :NaN, exp: exp}}
  end

  defp absolute(%Decimal{sign: sign, coef: coef, exp: exp})
       when sign in [1, -1] and ((is_integer(coef) and coef >= 0) or coef == :inf) and
              is_integer(exp) do
    {:ok, %Decimal{sign: 1, coef: coef, exp: exp}}
  end

  defp absolute(_amount) do
    {:error, :invalid_amount}
  end

  defp check_rate(rate) do
    if rate?(rate) do
      :ok
    else
      {:error, :invalid_rate}
    end
  end

  defp check_operand(%Decimal{sign: sign, coef: coef, exp: exp})
       when sign in [1, -1] and is_integer(coef) and coef >= 0 and is_integer(exp) do
    if exp in @minimum_exponent..@maximum_exponent do
      :ok
    else
      {:error, :exponent_out_of_range}
    end
  end

  defp check_operand(_decimal) do
    {:error, :not_finite}
  end

  defp result(sign, coef, exp) do
    if exp in @minimum_exponent..@maximum_exponent do
      {:ok, %Decimal{sign: sign, coef: coef, exp: exp}}
    else
      {:error, :exponent_out_of_range}
    end
  end

  # The coefficient, signed and scaled to `exp`, which is at most the
  # decimal's own exponent.
  defp signed_coef(%Decimal{sign: sign, coef: coef, exp: own_exp}, exp) do
    sign * coef * Integer.pow(10, own_exp - exp)
  end

  # The order of two integers.
  defp order(left, right) when left < right do
    :lt
  end

  defp order(left, right) when left > right do
    :gt
  end

  defp order(_left, _right) do
    :eq
  end

  # A zero sum is negative only when both addends are negative, as in
  # Decimal under every rounding mode but `:floor`.
  defp sum_sign(0, -1, -1) do
    -1
  end

  defp sum_sign(0, _left_sign, _right_sign) do
    1
  end

  defp sum_sign(sum, _left_sign, _right_sign) when sum < 0 do
    -1
  end

  defp sum_sign(_sum, _left_sign, _right_sign) do
    1
  end
end
