# Upgrading from Money 6.4.0

Most applications will see no change at all. Money 6.5.0 makes Money exact and deterministic at its edges: amounts that need more than one rounding, very wide amounts, negative amounts that are split, and input that is not a money. In ordinary use, adding, subtracting, multiplying, dividing, comparing, converting and formatting give the same results as Money 6.4.0.

Money 6.6.0 rounds to the digits that money is formatted with, which changes the result for some currencies. Read [Rounding and formatting agree](#rounding-and-formatting-agree) if you use one of them. It also corrects the billing days and credits of `Money.Subscription`. If you bill with it, read [Subscriptions](#subscriptions) before you upgrade. If you define your own currencies with a rounding increment, read [Custom currencies are checked](#custom-currencies-are-checked).

This guide says what to expect, where a result is different, and how to check your own code.

## Dependencies

Money 6.5.0 requires Localize 1.14 or later, where Money 6.4.0 accepted Localize 1.5. Localize 1.5 to 1.12.0 raise in number formatting when Decimal 3.2 is installed, so an application still on one of them updates Localize with Money:

```bash
mix deps.update ex_money localize
```

Money 6.6.0 requires Localize 1.15 or later, which rounds and formats with the same digits.

Money 6.6.0 checks for the optional `:digital_token` package when it is compiled, where earlier releases checked each time they ran. Upgrading compiles `ex_money`, so there is nothing to do now. If you add or remove `:digital_token` later, rebuild `ex_money` with `mix deps.clean ex_money --build`; [Digital tokens](readme.html#digital-tokens) in the README explains why.

## How we checked

The same 21,166 calls were run against Money 6.4.0 and Money 6.5.0, with the same `Decimal` and `Localize` versions. They cover 22 everyday amounts (such as `0`, `1.005`, `19.99`, `-200` and `1234.5678`) in ten currencies with zero to four digits and with cash rounding: USD, JPY, KWD, CHF, DKK, SEK, CAD, CLF, HUF and MRU. Each amount went through every rounding mode, splitting, spreading, arithmetic with integers, decimals and floats, conversion, sums and the predicates. The calls also include invalid arguments, but not subscriptions.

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

## Rounding and formatting agree

Money 6.6.0 rounds with Localize, using the digits and the rounding increment that `Money.to_string/2` formats with. So a money that is rounded and then formatted is written as it is without rounding first, given the same options.

### `round/2`, `split/3` and `spread/3` use CLDR digits

CLDR and ISO 4217 give some currencies a different number of digits. Formatting used the CLDR digits, and rounding the ISO digits. Rounding now uses the CLDR digits too:

```elixir
iex> Money.round(Money.new(:IDR, "15000.75"))
Money.new(:IDR, "15001")

iex> Money.round(Money.new(:IDR, "15000.75"), currency_digits: :iso)
Money.new(:IDR, "15000.75")

iex> Money.split(Money.new(:IDR, 100), 3)
{Money.new(:IDR, "33"), Money.new(:IDR, "1")}
```

Money 6.5.0 returned IDR 15000.75 for the first, and 33.33 with a remainder of 0.01 for the last. These currencies in current use are affected:

* **No digits, where ISO 4217 has two** — `:AFN`, `:ALL`, `:COP`, `:HUF`, `:IDR`, `:IRR`, `:KPW`, `:LAK`, `:LBP`, `:MGA`, `:MMK`, `:SOS`, `:SYP` and `:YER`.

* **No digits, where ISO 4217 has three** — `:IQD`.

* **Two digits, where ISO 4217 has none** — the codes for metals, units of account and testing, such as `:XAU`, `:XDR` and `:XXX`.

**If you store or charge amounts with ISO digits in one of these currencies, add `currency_digits: :iso`** to your calls of `Money.round/2`, `Money.split/3` and `Money.spread/3`. Credits computed by `Money.Subscription.change_plan/3` are rounded to the CLDR digits as well.

> #### `to_integer_exp/2` and `from_integer/3` still default to ISO digits {: .warning}
>
> These two are not affected, and their default now differs from the rest of Money. An integer does not say how many of its digits are decimals, and payment services take that number from ISO 4217, so changing it would change the amounts you send. To send the amount that `Money.to_string/2` shows, call `Money.round/2` first.

Their results are the same as before:

```elixir
iex> Money.to_integer_exp(Money.new(:IDR, 15000))
{:IDR, 1500000, -2, Money.new(:IDR, "0")}
```

### The increment of a custom currency

A custom currency's `:round_nearest` applies when `:currency_digits` is `:accounting`, which is the default. It no longer applies when you give `:iso` or a number of digits, which are rounded to the last digit.

### Negative amounts that round to zero

A negative amount that rounds to zero is formatted with its sign, whatever the digits of the currency. "-$0.00" was already written this way, and JPY -0.4 is now "-¥0" where it was "¥0".

### Spreading with `:half_up` or `:up`

`Money.spread/3` with `rounding_mode: :half_up` or `:up` could give a portion of zero a share of one unit, positive or negative, and with `:up` a portion a share of the opposite sign. A portion of zero now has a share of zero, and the other shares differ to match:

```elixir
iex> Money.spread(Money.new(:USD, "10.05"), [50, 0, 50], rounding_mode: :half_up)
[Money.new(:USD, "5.02"), Money.new(:USD, "0.00"), Money.new(:USD, "5.03")]
```

Money 6.5.0 returned 5.03, -0.01 and 5.03. Results that did not have such a share are the same as before, and the other rounding modes, including the default, are not affected.

### Very small amounts

`Money.round/2` returns an error for an amount with an exponent below -6176, where it gave zero.

## Subscriptions

These changes are in Money 6.6.0, and matter only if you use `Money.Subscription`. Money 6.4.0 behaves as Money 6.5.0 does in every example here.

### Billing days are kept

A monthly plan that starts on the 29th, 30th or 31st is billed on the last day of a shorter month and returns to its own day afterwards. `Money.Subscription.current_interval_start_date/2` used to stay on the 28th once it had passed through February.

```elixir
iex> plan = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month)
iex> subscription = Money.Subscription.new!(plan, ~D[2026-01-31])
iex> Money.Subscription.current_interval_start_date(subscription, today: ~D[2026-03-15])
~D[2026-02-28]
iex> Money.Subscription.current_interval_start_date(subscription, today: ~D[2026-04-05])
~D[2026-03-31]
```

Money 6.5.0 returned March 28th for April 5th. A yearly plan from February 29th is billed on February 28th in other years, where Money 6.5.0 gave the invalid date February 29th, 2025:

```elixir
iex> plan = Money.Subscription.Plan.new!(Money.new(:USD, 100), :year)
iex> Money.Subscription.next_interval_starts(plan, ~D[2024-02-29])
~D[2025-02-28]
```

**Check this before you upgrade if your application charges when the interval start date changes.** A customer billed on March 28th by Money 6.5.0 has an interval that starts on March 31st in Money 6.6.0. Code that takes a start date it has not seen as a reason to charge would charge that customer twice. Find the subscriptions that started on the 29th, 30th or 31st, including yearly ones that started on February 29th, and treat the corrected date as the interval you have already billed.

If you store the start of the current interval and pass it to `next_interval_starts/3`, `plan_days/3`, `days_remaining/4` or `change_plan/3` with a plan, pass the date the customer's plan first started as `:first_interval_started`. The billing day cannot be read from February 28th alone:

```elixir
iex> plan = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month)
iex> Money.Subscription.next_interval_starts(plan, ~D[2026-02-28])
~D[2026-03-28]
iex> Money.Subscription.next_interval_starts(plan, ~D[2026-02-28], first_interval_started: ~D[2026-01-31])
~D[2026-03-31]
```

### Credits are measured over the interval that was paid for

When a plan changes within an interval, `Money.Subscription.change_plan/3` credits the days that are left. It now divides by the days in the current interval, where it divided by the days in an interval starting on the date of the change. Monthly and yearly plans are affected when those lengths differ.

```elixir
iex> current = Money.Subscription.Plan.new!(Money.new(:USD, 31), :month)
iex> new = Money.Subscription.Plan.new!(Money.new(:USD, 62), :month)
iex> {:ok, change} =
...>   Money.Subscription.change_plan(current, new,
...>     current_interval_started: ~D[2026-01-15],
...>     effective: ~D[2026-01-31]
...>   )
iex> change.credit_amount
Money.new(:USD, "15.00")
iex> change.first_billing_amount
Money.new(:USD, "47.00")
```

The interval from January 15th has 31 days, of which 15 are left. Money 6.5.0 credited USD 16.61 and billed USD 45.39.

### Credits are rounded once

The credit is rounded once, from its exact value, and so are the days it pays for with `prorate: :period`. The default rounding mode is `:up`, so rounding twice could add a cent or a day.

```elixir
iex> plan = Money.Subscription.Plan.new!(Money.new(:USD, 35), :day, 30)
iex> {:ok, change} =
...>   Money.Subscription.change_plan(plan, plan,
...>     current_interval_started: ~D[2026-01-01],
...>     effective: ~D[2026-01-28],
...>     prorate: :period
...>   )
iex> {change.credit_amount, change.credit_days_applied}
{Money.new(:USD, "3.50"), 3}
```

Three days are left, and three are credited. Money 6.5.0 returned USD 3.51 and 4 days.

### The new plan is billed on the day it starts

A plan changed on one of its billing days keeps its billing day. A plan changed within an interval is billed from then on by the day of the change:

```elixir
iex> current = Money.Subscription.Plan.new!(Money.new(:USD, 28), :month)
iex> new = Money.Subscription.Plan.new!(Money.new(:USD, 56), :month)
iex> subscription = Money.Subscription.new!(current, ~D[2026-01-31])
iex> {:ok, subscription} =
...>   Money.Subscription.change_plan(subscription, new,
...>     effective: ~D[2026-02-10],
...>     today: ~D[2026-02-10]
...>   )
iex> [{change, _plan} | _older] = subscription.plans
iex> change.next_interval_starts
~D[2026-03-10]
```

Money 6.5.0 gave March 31st for the next interval.

### An interval extended by days of credit is one interval

A change with `prorate: :period` extends the first interval of the new plan by the days the credit pays for. `Money.Subscription.current_interval_start_date/2` now keeps to that interval until it ends, and the later intervals start from there:

```elixir
iex> current = Money.Subscription.Plan.new!(Money.new(:USD, 100), :month)
iex> new = Money.Subscription.Plan.new!(Money.new(:USD, 50), :month)
iex> subscription = Money.Subscription.new!(current, ~D[2026-01-01])
iex> {:ok, subscription} =
...>   Money.Subscription.change_plan(subscription, new,
...>     effective: ~D[2026-01-15],
...>     today: ~D[2026-01-15],
...>     prorate: :period
...>   )
iex> [{change, _plan} | _older] = subscription.plans
iex> {change.credit_amount, change.credit_days_applied, change.next_interval_starts}
{Money.new(:USD, "54.84"), 34, ~D[2026-03-21]}
iex> Money.Subscription.current_interval_start_date(subscription, today: ~D[2026-02-20])
~D[2026-01-15]
iex> Money.Subscription.current_interval_start_date(subscription, today: ~D[2026-03-25])
~D[2026-03-21]
iex> next = Money.Subscription.Plan.new!(Money.new(:USD, 80), :month)
iex> {:ok, subscription} =
...>   Money.Subscription.change_plan(subscription, next,
...>     effective: ~D[2026-02-20],
...>     today: ~D[2026-02-20]
...>   )
iex> [{second_change, _plan} | _older] = subscription.plans
iex> second_change.credit_amount
Money.new(:USD, "46.78")
```

Money 6.5.0 ignored the days of credit and gave February 15th and March 15th as the interval start dates.

The second change, on February 20th, credits the days left from the price and the credit that paid for them: USD 104.84 over 65 days. Money 6.5.0 counted only the price, over one month.

**Check this before you upgrade** if you use `prorate: :period` and charge when the interval start date changes. Such a customer is next due on the `:next_interval_starts` of the change, March 21st here, but an application on Money 6.5.0 may already have charged on February 15th and March 15th, and would charge again on March 21st. Find the subscriptions with a change whose `:credit_days_applied` is above zero, and settle what was charged before the credit ran out.

Give `change_plan/3` the subscription rather than the plan, since a plan alone does not say that its interval was extended.

### Free plans and `:credit_period_ends`

No number of free days uses up a credit, so `prorate: :period` returns an error for a new plan with a price of zero, where Money 6.5.0 raised. Use `prorate: :price`, which carries the credit forward.

```elixir
iex> current = Money.Subscription.Plan.new!(Money.new(:USD, 35), :day, 30)
iex> free = Money.Subscription.Plan.new!(Money.new(:USD, 0), :day, 30)
iex> Money.Subscription.change_plan(current, free,
...>   current_interval_started: ~D[2026-01-01],
...>   effective: ~D[2026-01-28],
...>   prorate: :period
...> )
{:error, {Money.Subscription.PlanError, "Cannot apply a credit as days of a plan with a price of zero. Use `prorate: :price`"}}
```

`:credit_period_ends` in the `t:Money.Subscription.Change.t/0` is `nil` when no days are credited, where it was the day before the change.

### Bad arguments return errors

`Money.Subscription.change_plan/3` returns an error for plans in different currencies and for an invalid plan, subscription, date or option, where Money 6.5.0 raised:

```elixir
iex> dollars = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month)
iex> euros = Money.Subscription.Plan.new!(Money.new(:EUR, 10), :month)
iex> Money.Subscription.change_plan(dollars, euros, current_interval_started: ~D[2026-01-01])
{:error, {ArgumentError, "Cannot change between plans with different currencies. Received :USD and :EUR."}}
iex> Money.Subscription.change_plan(dollars, dollars)
{:error, {ArgumentError, "change_plan requires the option :current_interval_started"}}
```

An effective date outside the current interval is an error too. Money 6.5.0 gave a negative credit, and so a bill above the price, for a later date, and a credit above the price for an earlier one:

```elixir
iex> plan = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month)
iex> subscription = Money.Subscription.new!(plan, ~D[2026-01-01])
iex> Money.Subscription.change_plan(subscription, plan, today: ~D[2026-01-10], effective: ~D[2026-02-02])
{:error, {Money.Subscription.DateError, "The effective date ~D[2026-02-02] is outside the current interval, which starts on ~D[2026-01-01] and is followed by the next on ~D[2026-02-01]."}}
```

To change a plan later than that, make the change once the interval it belongs to has started. If you give `change_plan/3` a plan, `:current_interval_started` must be the start of the current interval, not the date the customer first subscribed.

`Money.Subscription.new/3` returns an error for a plan whose price is not a finite money, and for a date that does not exist, such as one in month 13. Money 6.5.0 accepted both, and only a later change or bill showed the mistake.

Code that rescues an exception from `change_plan/3` should match the error instead, or call `Money.Subscription.change_plan!/3`, which raises it.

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

### Custom currencies are checked

Money 6.6.0 checks the digits and rounding increments of a currency when it is defined. An increment is an integer that counts units of the last digit, so a currency with 2 digits that rounds to the nearest 0.05 has `round_nearest: 5`. The documentation used to give `0.05`, which was accepted and then made `Money.round/2` return an error:

```elixir
iex> {:error, exception} = Money.Currency.new(:XAE, name: "XAE currency", round_nearest: 0.05)
iex> Exception.message(exception)
"Invalid :round_nearest for the currency :XAE. It must be a non-negative integer in units of the last digit, such as 5 to round to 0.05 with 2 digits. Found 0.05"
```

**Check your `:custom_currencies` configuration.** A currency with an invalid increment or digits is no longer registered when the application starts, so using it returns `Money.UnknownCurrencyError`. A warning in the log names the currency and the option. `:round_nearest`, `:cash_round_nearest`, `:digits` and `:cash_digits` are checked.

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

* **`current_interval_start_date(` and `next_interval_starts(`** — plans that started on the 29th, 30th or 31st have different dates, so check that no interval is billed twice.

* **`Money.round(`, `split(` and `spread(` with no `:currency_digits`** — amounts in a currency listed under [Rounding and formatting agree](#rounding-and-formatting-agree) round to other digits.

* **`round_nearest`** — an increment must be an integer in units of the last digit, or the currency is not registered.

* **`change_plan(`** — credits and the next billing date can differ, `credit_period_ends` can be `nil`, and bad arguments return an error.

The [changelog](https://hexdocs.pm/ex_money/changelog.html) lists every fix in both releases.
