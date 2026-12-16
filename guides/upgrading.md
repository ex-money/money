# Upgrading from Money 6.4.0

Most applications will see no change at all. This release makes Money exact and deterministic at its edges: amounts that need more than one rounding, very wide amounts, negative amounts that are split, and input that is not a money. In ordinary use, adding, subtracting, multiplying, dividing, comparing, converting and formatting give the same results as Money 6.4.0.

This guide says what to expect, where a result is different, and how to check your own code.

## Dependencies

Money 6.5.0 requires Localize 1.14 or later, where Money 6.4.0 accepted Localize 1.5. Localize 1.5 to 1.12.0 raise in number formatting when Decimal 3.2 is installed, so an application still on one of them updates Localize with Money:

```bash
mix deps.update ex_money localize
```

## How we checked

The same 21,166 calls were run against Money 6.4.0 and against this release, with the same `Decimal` and `Localize` versions. They cover 22 everyday amounts (such as `0`, `1.005`, `19.99`, `-200` and `1234.5678`) in ten currencies with zero to four digits and with cash rounding: USD, JPY, KWD, CHF, DKK, SEK, CAD, CLF, HUF and MRU. Each amount went through every rounding mode, splitting, spreading, arithmetic with integers, decimals and floats, conversion, sums and the predicates. The calls also include invalid arguments.

What the comparison found:

* **No change** — `add/2`, `sub/2`, `mult/2`, `div/2`, `compare/2`, `cmp/2`, `cross_rate/3`, `negate/1`, `abs/1`, `normalize/1`, `to_string/2`, `from_integer/3` and `to_integer_exp/2` with the currency's own digits returned exactly what Money 6.4.0 returned, for every valid input.

* **No change after rounding** — `to_currency/3` and `sum/2` across currencies can differ in the 34th significant digit, because a conversion is now rounded once rather than twice. None of the 236 such differences changed the result once it was rounded to the currency's digits.

* **A different result** — cash rounding of amounts with more digits than the currency, `put_fraction/2`, `split/3` of a negative amount, and `spread/3` with cash rounding. Each has a section below.

* **An error instead of an exception** — invalid arguments to most functions now return `{:error, {exception, message}}` where they raised.

## Results that are different

### Cash rounding rounds once

`Money.round/2` with `currency_digits: :cash` rounded to the currency's digits first and then to the cash increment, so an amount near a boundary could be rounded twice in the same direction. It now rounds once, to the nearest multiple of the increment.

```elixir
iex> Money.round(Money.new(:DKK, "1.749"), currency_digits: :cash)
Money.new(:DKK, "1.50")
```

Money 6.4.0 returned DKK 2.00. Only amounts with more decimal places than the currency are affected, which is typical after a division, a conversion or a percentage. `Money.to_integer_exp/2` with `currency_digits: :cash` rounds the same way.

### `put_fraction/2` keeps the whole part

`Money.put_fraction/2` replaces the fractional part of an amount, for price endings such as `.99`. In Money 6.4.0 it added one to the whole part, ignored the sign and computed through floats. It now keeps the whole part and sign and sets exactly the currency's digits.

```elixir
iex> Money.put_fraction(Money.new(:USD, "2.51"), 99)
Money.new(:USD, "2.99")
iex> Money.put_fraction(Money.new(:USD, "19.99"))
Money.new(:USD, "19.00")
iex> Money.put_fraction(Money.new(:KWD, "2.49"), 50)
Money.new(:KWD, "2.050")
```

Money 6.4.0 returned USD 3.99, USD 20.0 and KWD 2.95. The fraction is a count of the currency's smallest units, so a fraction that does not fit is an error, and a currency without digits accepts only `0`:

```elixir
iex> Money.put_fraction(Money.new(:JPY, 1), 99)
{:error, {Money.InvalidAmountError, "A fraction of 99 is invalid for currency :JPY, which has 0 digits"}}
iex> Money.put_fraction(Money.new(:JPY, 1))
Money.new(:JPY, "1")
```

If you used `put_fraction/2` to round a price up to the next ending, round first with `Money.round/2` and `rounding_mode: :ceiling`, then put the fraction.

### `split/3` of a negative amount

`Money.split/3` returns a share and a remainder that add up to the amount. For a negative amount, Money 6.4.0 rounded the share away from zero and returned a remainder of the other sign. The share is now truncated towards zero and the remainder has the money's sign.

```elixir
iex> Money.split(Money.new(:USD, -200), 3)
{Money.new(:USD, "-66.66"), Money.new(:USD, "-0.02")}
```

Money 6.4.0 returned USD -66.67 with a remainder of USD 0.01. Positive amounts are not affected.

### `spread/3` with cash rounding

`Money.spread/3` with `currency_digits: :cash` now rounds the amount once, as above, and computes every share exactly, so the shares always add up to the rounded amount.

```elixir
iex> Money.spread(Money.new(:DKK, "1.749"), 3, currency_digits: :cash)
[Money.new(:DKK, "0.50"), Money.new(:DKK, "0.50"), Money.new(:DKK, "0.50")]
```

Money 6.4.0 returned shares of DKK 1.00, 0.50 and 0.50, which add up to 2.00. Where a remainder is shared out, the share that receives it can differ from Money 6.4.0. Without cash rounding the shares are the same, except that a zero share of a negative amount is now `0` rather than `-0`.

## Same value, different digits

Some results now carry a different number of decimal places, while their value is unchanged. A multi-currency sum is one example:

```elixir
iex> rates = %{AUD: Decimal.new(2), USD: Decimal.new(1)}
iex> Money.sum([Money.new(:USD, 100), Money.new(:USD, 200), Money.new(:AUD, 50)], rates)
{:ok, Money.new(:USD, "325")}
```

Money 6.4.0 returned USD 325.0. `Money.equal?/2`, `Money.compare/2` and `Money.to_string/2` treat both as the same, but `==` and pattern matching on the struct do not. Compare monies with `Money.equal?/2` or `Money.compare/2`, and round with `Money.round/2` before you store or display a computed amount.

## Invalid input returns errors

Most functions now return `{:error, {exception, message}}` for arguments they cannot use, where Money 6.4.0 raised `FunctionClauseError`, `ArithmeticError` or another exception.

```elixir
iex> Money.add(Money.new(:USD, 1), nil)
{:error, {Money.Invalid, "Cannot add Money.new(:USD, \"1\") and nil"}}
iex> Money.round(nil)
{:error, {Money.Invalid, "Cannot round nil"}}
```

This applies to `add/2`, `sub/2`, `mult/2`, `div/2`, `compare/2`, `cmp/2`, `min/2`, `max/2`, `clamp/3`, `round/2`, `split/3`, `spread/3`, `sum/2`, `negate/1`, `abs/1`, `to_string/2`, `to_currency/3`, `cross_rate/3`, `put_fraction/2`, `to_integer_exp/2` and the constructors. The bang functions, such as `Money.add!/2`, still raise. If your code rescues one of these exceptions, handle the error tuple instead.

### Predicates raise `ArgumentError`

Predicates answer a question about a money, so they cannot return an error tuple, which would be truthy. `zero?/1`, `positive?/1`, `negative?/1`, `integer?/1`, `equal?/2` and `within?/3` raise `ArgumentError` for anything that is not a money, as the standard library's predicates do.

```elixir
iex> Money.equal?(Money.new(:USD, 1), nil)
** (ArgumentError) Money.equal?/2 expects a money with a Decimal amount. Found nil
```

Money 6.4.0 returned `false` from `equal?/2` here, and raised `FunctionClauseError` from the others. If you call `equal?/2` with a value that may be `nil`, test for `nil` first.

### Exchange rates are checked

`Money.to_currency/3` and `Money.cross_rate/3` accept a rate as a `Decimal`, an integer or a numeric string, and require it to be positive and finite. A zero, negative or NaN rate converted every amount to zero, to the other sign or to NaN, and a float or `nil` raised. They now return an error that names the currency:

```elixir
iex> Money.to_currency(Money.new(:USD, 100), :EUR, %{USD: 1, EUR: 0})
{:error, {Money.ExchangeRateError, "The exchange rate for :EUR must be a positive finite number. Found 0"}}
```

## Very wide amounts and the `Decimal` context

Arithmetic no longer depends on the process's `Decimal.Context`. Money 6.4.0 rounded each result to the context's precision, so an application that lowered the precision lost digits without an error:

```elixir
iex> Decimal.Context.with(%Decimal.Context{precision: 5}, fn ->
...>   Money.add(Money.new(:USD, "1234.56"), Money.new(:USD, "0.01"))
...> end)
{:ok, Money.new(:USD, "1234.57")}
```

Money 6.4.0 returned USD 1234.6. Addition, subtraction, multiplication, negation, sums and comparisons are exact for any amount. Division, and so conversion, rounds to 34 significant digits with banker's rounding. With the default context this changes nothing until a result is wider than 34 digits:

```elixir
iex> {:ok, product} = Money.mult(Money.new(:USD, "12345678901234567890.12"), Decimal.new("1234567890.1234567890"))
iex> Decimal.to_string(product.amount)
"15241578753238836750338668134.316720024680"
```

Money 6.4.0 rounded that product to 34 digits. `split/3`, `spread/3`, `to_integer_exp/2` and `normalize/1` also keep every digit of such amounts. An exponent outside -6176 to 6144, which `Decimal` cannot represent in its default context, is an error rather than an infinite amount.

## Checking your application

Most applications need no change. These searches find the code that may:

* **`put_fraction`** — check each call against the new results above.

* **`split(` with an amount that can be negative** — the share and remainder of a negative amount are different.

* **`currency_digits: :cash`** — amounts with more digits than the currency can round to a different multiple.

* **`equal?(` with a value that can be `nil`** — this now raises.

* **`rescue` around Money calls** — most of these now return an error tuple instead.

* **`==` or a pattern match on a computed `%Money{}`** — compare with `Money.equal?/2`, or round first.

The [changelog](https://hexdocs.pm/ex_money/changelog.html) lists every fix in this release.
