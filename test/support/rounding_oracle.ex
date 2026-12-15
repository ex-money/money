defmodule Money.RoundingOracle do
  @moduledoc false

  # The reference for `Money.round/2` to an increment: the multiple of
  # `increment * 10^-digits` that a rounding mode chooses for the amount
  # itself, computed with exact integer fractions and written out with
  # `digits` fraction digits.

  @modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  def modes do
    @modes
  end

  # Amounts with fewer, as many and more fraction digits than `digits`,
  # both signs and zero, every tie in range, a 31-digit amount and
  # positive exponents.
  def amounts(digits) do
    small_amounts(digits) ++ wide_amounts(digits) ++ scaled_amounts()
  end

  defp small_amounts(digits) do
    for exp <- -(digits + 6)..-digits//1, coef <- -250..250 do
      Decimal.new(sign(coef), abs(coef), exp)
    end
  end

  defp wide_amounts(digits) do
    for coef <- -60..60 do
      Decimal.new(1, Integer.pow(10, 30) + coef, -(digits + 1))
    end
  end

  defp scaled_amounts do
    for exp <- 1..2, coef <- -40..40 do
      Decimal.new(sign(coef), abs(coef), exp)
    end
  end

  defp sign(integer) when integer < 0 do
    -1
  end

  defp sign(_integer) do
    1
  end

  def round(%Decimal{sign: sign, coef: coef, exp: exp}, digits, increment, mode) do
    # amount / unit = sign * numerator / denominator
    shift = exp + digits

    {numerator, denominator} =
      if shift >= 0 do
        {coef * Integer.pow(10, shift), increment}
      else
        {coef, increment * Integer.pow(10, -shift)}
      end

    quotient = div(numerator, denominator)
    remainder = rem(numerator, denominator)
    multiples = quotient + away(mode, sign, quotient, 2 * remainder, denominator)

    Decimal.new(sign, multiples * increment, -digits)
  end

  defp away(_mode, _sign, _quotient, 0, _denominator) do
    0
  end

  defp away(:down, _sign, _quotient, _twice, _denominator) do
    0
  end

  defp away(:up, _sign, _quotient, _twice, _denominator) do
    1
  end

  defp away(:ceiling, sign, _quotient, _twice, _denominator) do
    if sign == 1 do
      1
    else
      0
    end
  end

  defp away(:floor, sign, _quotient, _twice, _denominator) do
    if sign == -1 do
      1
    else
      0
    end
  end

  defp away(_half, _sign, _quotient, twice, denominator) when twice > denominator do
    1
  end

  defp away(_half, _sign, _quotient, twice, denominator) when twice < denominator do
    0
  end

  defp away(:half_up, _sign, _quotient, _twice, _denominator) do
    1
  end

  defp away(:half_down, _sign, _quotient, _twice, _denominator) do
    0
  end

  defp away(:half_even, _sign, quotient, _twice, _denominator) do
    rem(quotient, 2)
  end
end
