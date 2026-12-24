# Changelog

**Note** `ex_money` 5.17.0 and later is supported on Elixir 1.12 and later versions only.

## Money v6.6.0

This is the changelog for Money v6.6.0 released on December 22nd, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

The billing days and credits of `Money.Subscription` can differ from earlier releases. The [upgrading guide](https://hexdocs.pm/ex_money/upgrading.html#subscriptions) shows how and what to check in your code.

**Check before upgrading if your application charges when the interval start date changes.** Subscriptions billed on the 29th, 30th or 31st can have a corrected start date for an interval already billed, March 31st where it was March 28th, and must not be charged for it again. The same applies to a plan changed with `prorate: :period`, whose first interval now lasts until its days of credit run out.

**`Money.round/2` now rounds to the CLDR digits by default, not the ISO 4217 digits.** Amounts in currencies whose digits differ, such as `:IDR`, `:COP` and `:HUF`, round to whole units. The [upgrading guide](https://hexdocs.pm/ex_money/upgrading.html#rounding-and-formatting-agree) lists them and shows how to keep the ISO digits.

### Breaking Changes

* `Money.round/2`, `Money.split/3` and `Money.spread/3` default to `currency_digits: :accounting`, as `Money.to_string/2` does, where they defaulted to `:iso`. So IRR 1.5 rounds to 2, not 1.50; `Money.to_integer_exp/2` and `Money.from_integer/3` still default to `:iso`.

* `Money.round/2` rounds with `Localize.Currency.round/3`, whose digits and increment also format money, so a rounded money is written as the unrounded one is. This requires Localize 1.15.

* `:iso` and an integer `:currency_digits` no longer apply the `:round_nearest` of a custom currency; `:accounting`, the default, does. An amount with an exponent below -6176 returns an error, where it rounded to zero.

* A negative amount that rounds to zero is formatted with its sign in a currency with no digits, so JPY -0.4 is "-¥0" where it was "¥0". `Money.round/2` already kept the sign, as did "-$0.00".

### Bug Fixes

* `Money.spread/3` with `rounding_mode: :half_up` or `:up` no longer gives a portion of zero a share, or a portion a share of the opposite sign. So USD 0.01 across `[1, 0, 1]` has no share of -0.01. Thanks to @shahryarjb for #216.

* `currency_digits: false` returns an error from every function that takes the option, `Money.to_integer_exp/2` and `Money.from_integer/3` included, where it meant the default. Only `nil`, or leaving the option out, does.

* `rounding_mode: false` returns an error from `Money.round/2`, `Money.split/3`, `Money.spread/3` and `Money.to_integer_exp/2`, as it does from `Money.to_string/2`, where it meant `:half_even`.

* `Money.Subscription.change_plan/3` measures the credit over the days of the current interval, where it used the length of an interval starting on the change date. So 15 of the 31 days from January 15th left on a USD 31 plan credit 15.00 where they credited 16.61.

* `Money.Subscription.change_plan/3` rounds the credit once and computes the credit days from its exact value through the new `Money.Proration`, whatever the caller's `Decimal.Context`. So 3 of 30 days left at USD 35 credit 3.50 (was 3.51), or 3 days of the same plan (was 4).

* `Money.Subscription.change_plan/3` with `prorate: :period` returns `{:error, {exception, message}}` where it raised for a new plan with a price of zero, as does a current plan of no days. `:credit_period_ends` is `nil` when no days are applied, where it was the day before the change.

* `Money.Subscription` keeps the billing day of monthly and yearly plans. A plan from January 31st bills on March 31st after February 28th (was March 28th), and `next_interval_starts/3` gives February 28th, 2025 for a yearly plan from February 29th, 2024, where it gave an invalid date.

* `Money.Subscription.change_plan/3` bills a plan changed within an interval on the day of the change. A plan billed on the 31st and changed on February 10th next bills on March 10th, where it billed on March 31st.

* `Money.Subscription.current_interval_start_date/2` treats an interval extended by `prorate: :period` as one interval, and later ones start from its end. `Money.Subscription.change_plan/3` within it credits the price and the earlier credit, where it lost the credit.

* `Money.Subscription.change_plan/3` returns `{:error, {exception, message}}` for plans in different currencies and for an invalid plan, subscription, date or option, where it raised. That includes a missing `:current_interval_started`, for which only `Money.Subscription.change_plan!/3` now raises.

* `Money.Subscription.change_plan/3` returns a `Money.Subscription.DateError` for an effective date outside the current interval, where the credit was negative or more than the price. The day the next interval starts is still accepted.

* `Money.Subscription.new/3` returns an error for a plan whose price is not a finite `t:Money.t/0`, and for a date that does not exist, where it accepted both. Options that are not a keyword list return an error, where they raised.

* `Money.Subscription.Plan.new/3` refuses an `interval_count` of zero or less, for which `Money.Subscription.current_interval_start_date/2` never returned. The functions of `Money.Subscription` that change or start a plan return a `Money.Subscription.PlanError` for a map with such a count.

* `Money.Currency.new/2` refuses a `:round_nearest`, `:cash_round_nearest`, `:digits` or `:cash_digits` that `Money.round/2` cannot use, such as `round_nearest: 0.05`. An increment counts units of the last digit, so it is `5` for 0.05 with 2 digits; the documentation gave `0.05`.

* `Money.ExchangeRates.Retriever.reconfigure/2` cancels the scheduled retrieval of the latest rates. A retriever reconfigured to `retrieve_every: :never` no longer crashes when the old timer fires, and one given a new interval no longer retrieves on both. Thanks to @etareduction for #214.

* `Money.to_string/2` with `currency_digits: :cash` formats a custom currency that has no cash increment, where it raised `ArithmeticError`. `Money.Currency.new/2` sets its `:cash_rounding` to `0`, not `nil`.

### Enhancements

* `Money.to_string/2` accepts an integer `:currency_digits`, as `Money.round/2` does, where it was ignored, and returns an error for an invalid one. So `Money.new(:USD, "1.234", currency_digits: 3)` is formatted as "$1.234", not "$1.23", including when interpolated.

* `Money.to_range_string/3` and `Money.to_range_string!/3` format a range of money with the currency written once, as in "$20.00–40.00" and "20,00–40,00 €". Options are those of `Money.to_string/2` except `:wrapper`, and `:approximate`.

* `Money.spread/3` accepts `t:Decimal.t/0` portions, alone or mixed with integers and floats, and keeps all their digits. An improper list of portions returns an error, where it raised.

* Without the optional `:digital_token` package, `Money.parse/2`, and `Money.new/3` with a string currency, no longer search the code path for it on every call in `mix` and `iex`. Thanks to @alan for #215.

* The optional `:digital_token` package is checked for only when `ex_money` is compiled. After adding or removing it, run `mix deps.clean ex_money --build`, as [Digital tokens](https://hexdocs.pm/ex_money/readme.html#digital-tokens) explains.

## Money v6.5.0

This is the changelog for Money v6.5.0 released on December 16th, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

Most applications see no change. The [upgrading guide](https://hexdocs.pm/ex_money/upgrading.html) shows which results differ from Money 6.4.0 and how to check your code.

Money 6.5.0 requires Localize 1.14 or later, where 6.4.0 accepted 1.5. Localize 1.5 to 1.12.0 raise in number formatting with Decimal 3.2, and the suite runs against 1.14 alone.

### Bug Fixes

* `Money.round/2` rounds an amount once, to the multiple of the rounding increment its rounding mode chooses, where it rounded to the currency digits first. So `:DKK` 1.749 in cash is 1.50 where it was 2.00, and `:MRU` 0.299 is 0.20 where it was 0.40.

* `Money.split/3` documents that its share is always the quotient truncated to the rounding unit: `:rounding_mode` is checked but never changed the result, since a share rounded away from zero was rounded again with `:down`.

* `Money.split/3` gives the remainder the money's sign, so `-200` in three parts leaves `-0.02` where it left `+0.01`. It returns `{:error, {exception, message}}` for parts that are not a positive integer, an unknown currency or an invalid option, where it raised.

* `Money.round/2` returns `{:error, {exception, message}}` where it raised: for an invalid `:rounding_mode` or options, `:currency_digits` above 6143, an infinite amount and a value that is not a money. It rounds with integers alone, so amounts wider than the Decimal precision round exactly and the caller's `Decimal.Context` no longer matters.

* `Money.div/2` returns `{:error, {exception, message}}` where it raised: for a zero divisor, a value that is not a money, an amount that is not a `Decimal`, and a quotient whose exponent is out of range.

* `Money.put_fraction/2` keeps the integer part and sign and uses the currency's digits through the new `Money.Rounding.put_fraction_decimal/3`, so USD 2.51 with 99 is 2.99 (was 3.99), USD 1.99 with 0 is 1.00 (was 2.0) and KWD 2.4 with 50 is 2.050 (was 2.95). It returns an error for a fraction outside 0 to `10^digits - 1`, an infinite amount or a value that is not a money.

* `Money.add/2`, `Money.sub/2` and `Money.mult/2` return `{:error, {exception, message}}` where they raised: for a value that is not a money, an amount that is not a `Decimal`, an operation Decimal refuses (±Infinity less ±Infinity) and a result whose exponent is out of range.

* `Money.spread/3` returns the error `Money.round/2` gives for an invalid `:rounding_mode`, `:currency_digits` or options list, where it raised.

* `Money.add/2`, `Money.sub/2` and `Money.mult/2` are exact and `Money.div/2` rounds to 34 digits with banker's rounding, whatever the caller's `Decimal.Context`, through the new `Money.Arithmetic`. `Money.to_currency/3` rounds a conversion once, so `:ABCD` 10 at 10 to the dollar is USD 1 (was 1.0).

* `Money.split/3` truncates the exact quotient through the new `Money.Rounding.split_decimal/4`, so an amount of 33 or more digits no longer leaves a remainder of the other sign (USD 140.01999999999999999999999999999999 in 7001 parts left -1E-32). An exponent above 6144 or below -6176 returns an error where it raised.

* `Money.spread/3` returns `{:error, {exception, message}}` where it raised: for a count of portions below one, an empty list, portions that sum to zero, a mix of numbers and monies or monies in more than one currency, and an amount that is not a money.

* `Money.spread/3` computes every share exactly through the new `Money.Rounding.spread_decimal/5` and rounds the amount with the caller's options, so cash shares add up to the total (`:DKK` 1.01 in cash halves were 0.50 + 0.50 against a total of 1.01) and integer and float portions no longer go through floats (USD 1E40 in thirds was off by 1E24).

* `Money.to_integer_exp/2`, through the new `Money.Rounding.integer_exp_decimal/4`, and `Money.normalize/1` keep every digit of an amount wider than 34 digits and no longer follow the caller's `Decimal.Context` (USD 10^40 + 0.125 lost its 12 cents). `Money.to_integer_exp/2` returns an error for a NaN amount and a value that is not a money, where it raised.

* `Money.zero?/1`, `positive?/1`, `negative?/1`, `integer?/1`, `equal?/2` and `within?/3` raise `ArgumentError` naming the value for anything that is not a money with a Decimal amount; `equal?/2` returned `false` for a non-money. `zero?/1`, `positive?/1` and `negative?/1` read the amount alone, so an unknown currency no longer makes them `false`.

* `Money.new/3`, `from_integer/3`, `from_float/3`, `parse/2`, `to_string/2`, `localize/2`, `split/3`, `to_currency/3`, `cross_rate/3`, `zero/2`, `to_decimal/1`, `to_currency_code/1`, `normalize/1` and `put_format_options/2` return `{:error, {exception, message}}` for invalid arguments where they raised, and a money whose amount is not a Decimal inspects as its struct.

* `Money.negate/1`, `negate!/1` and `abs/1` are exact through the new `Money.Arithmetic.negate_money/1` and `abs_money/1`, where they rounded to the caller's `Decimal.Context` and lost digits of amounts wider than 34. They return `{:error, {exception, message}}` for what is not a money, where they raised.

* `Money.to_currency/3` and `cross_rate/3` refuse an exchange rate that is not a positive finite number with `{:error, {Money.ExchangeRateError, message}}` naming the currency, where a negative, zero or NaN rate converted, and a float or `nil` raised. They convert through the new `Money.Arithmetic.convert/3` and `cross_rate/2`, rounding once.

* `Money.sum/2` returns `{:error, {exception, message}}` where it raised: for an empty list, a value that is not a money, and an add error before the last money. It adds monies of one currency exactly through the new `Money.Arithmetic.sum_money/1`.

* `Money.compare/2`, `cmp/2`, `min/2`, `max/2` and `clamp/3` return `{:error, {exception, message}}` where they raised: for a NaN amount and a value that is not a money. They compare exactly with integers through the new `Money.Arithmetic.compare/2`.

* `Money.round/2`, `split/3`, `spread/3`, `to_integer_exp/2` and `from_integer/3` return `Money.InvalidCurrencyError` for a custom currency with invalid digits, where `round/2` blamed the amount and `from_integer/3` built a wrong amount. Options are resolved by the new `Money.Rounding.rounding_terms/2`.

## Money v6.4.0

This is the changelog for Money v6.4.0 released on December 7th, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

Money now requires Decimal 3.1 or later, the only versions it is tested against; Decimal 1.x and 2.x are no longer accepted.

### Bug Fixes

* `Money.round/2` rounds to a cash increment in a currency with no cash digits (`:HUF`), to a custom currency's `:round_nearest` with no digits, and with `currency_digits: :cash` in a custom currency with no cash increment, where each raised. Thanks to @RicardoMurad for the report and fix in #212.

* `Money.round/2` returns `{:error, {Money.InvalidDigitsError, message}}` for an invalid `:currency_digits` where it raised `MatchError`, and keeps the currency's cash digits for an increment such as `:DKK`'s 0.50 (`"123.50"`, where it was `"123.5"`).

## Money v6.3.1

This is the changelog for Money v6.3.1 released on November 18th, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* `Money.Currency.currency_for_code/1` finds a currency the process locale does not list, such as the Kuwaiti dinar in `ady`, through the locale's parents and then the default locale, where it returned `Money.UnknownCurrencyError`. So `Money.round/2`, `Money.to_integer_exp/2`, `Money.from_integer/3` and `Money.put_fraction/2` work in any process locale.

## Money v6.3.0

This is the changelog for Money v6.3.0 released on October 30th, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

Two changes to know about when upgrading. The error module `Money.parse/2` returns follows the reason: currency text that names no currency is `Money.UnknownCurrencyError`, where some of it was `Money.ParseError`, and an amount that cannot be read in a currency it found is `Money.Invalid`; code that matches on the module should be checked against the [parsing guide](https://hexdocs.pm/ex_money/parsing.html). `Money.new/3` with a string amount reads it with the locale's separators as before, now through Localize's parser, and takes three to four times as long as in 6.2 (20 µs where it took 6); a program that holds its own decimal passes a `t:Decimal.t/0`, which takes 2 µs.

### Enhancements

* `Money.parse/2` reads amounts with `Localize.Number.Parser.parse_currency_amount/2`, so it reads what Localize formats: a currency's own separators (`fr-CH` "1’234.56 CHF"), Unicode minus signs, bidi marks and "5.–" whole amounts. Requires Localize 1.5; `nimble_parsec` is no longer a dependency.

* `Money.parse/2` reads a digital token identifier, such as "Q9PB7XDNF 5", so an amount in a token whose name several tokens share can be parsed. A space separates the identifier from the number.

* The [parsing guide](https://hexdocs.pm/ex_money/parsing.html) describes what `Money.parse/2` and `Money.new/3` read and what they refuse, with examples.

### Bug Fixes

* `Money.parse/2` and `Money.new/3` with a string amount return `Localize.LocaleNotFoundInCacheError` for a locale whose data is not installed, where they read with English data: `en-AU` "$5" was US dollars and `de` "1.234,56 €" €1.23456.

* `Money.new/3` and `Money.parse/2` refuse a string amount that could be two amounts rather than guess one: `de` "0.5", "1.23" and "1234.56" and `en` "0,5" and "1,23", which read as 5, 123, 123456, 5 and 123, `fr` "1.234", which read as 1.234, and `de-AT` "100.00", where a period groups the euro. They read the same string the same way, with Localize.

* With `:digital_token` installed, `Money.parse/2` refuses currency text that names both a token and an ISO 4217 currency, such as `₮` (Tether and the tugrik), except in the currency's own locale (`mn` "₮5" is the tugrik); an ISO 4217 code such as `EUR` still names its currency.

* `Money.parse/2` and `Money.new/3` refuse a digital token name several tokens share unless one of them is native, where they took the first in digital_token's index: "BTC" is Bitcoin, but "ETH", "USDT" and "USDC" are refused; a token identifier still names its token.

* A digital token amount inspects with its identifier where its short name does not read back as the same token: `Money.new("Q9PB7XDNF", "5")` (one USDT of several), where it inspected as `Money.new("USDT", "5")`.

* `Money.parse/2` recognises a digital token by its symbol, so what `Money.to_string/2` writes ("₿1.234") parses back. A token amount is read with the locale's separators and the root locale's and refused where they differ: `Money.new("BTC", "1.234", locale: "de")` was 1234 BTC.

* `Money.new/3` and `Money.parse/2` read a `de-AT` or `fr-CH` amount written with either the currency's separators or the plain-number ones: `€ 1.234,56` and `1'234,56 CHF` both read, and `de-AT` "1.234 EUR" is 1234 euros, not 1.234. Thanks to @rubas for #208 and #209.

* `Money.parse/2` matches currency text after NFKC normalization, so `ja` "¥1.00" and a fullwidth "＄1.00" read; the number is not normalized, so "$5²" is refused.

* `Money.parse/2` reads a narrow letter abbreviation only for the locale's own currency, so Swiss "15 Rp." (15 Rappen) is refused where it read as 15 rupiah; a currency sign naming one currency, such as `en-AU` "€5", still reads.

* `Money.parse/2` refuses a symbol several of the locale's currencies share, such as "$" in `fr`, `es` and `nl`, which read as the New Zealand dollar.

* `Money.parse/2` refuses one to three digits, a decimal mark and three more in a currency of fewer decimal places, since they may be a thousands group: `de` "73,460 €" read as 73.46 and `en` "USD 1.234" as 1.234.

* `Money.parse/2` reads a historic currency only by its code or name, so `ru` "6 300 Р" is refused where it read as RUR, the ruble of 1991–1998, and `bg` "230 лв." is refused now the euro has replaced the lev.

* `Money.parse/2` with `:fuzzy` refuses a currency text that two currencies match equally closely, where it took the first alphabetically: `fr` "100 dollars" read as the Fiji dollar.

* `Money.parse/2` refuses a sign inside accounting parentheses: "($-127.54)" read as 127.54, where others read it as -127.54.

* `Money.parse/2` and `Money.new/3` refuse a minus before a decimal mark with no digit ahead of it: Swiss "Fr. –.15" and Dutch "€ -,50" write a dash for the zero there, and read as negative amounts.

* `Money.parse/2` reads "$.50" as 0.50, not 50: a mark between the currency and the digits is the currency's only where CLDR writes the currency with it, as in `da` "kr.5", and an amount where it is neither that nor the decimal mark, such as `nb` "kr.5", is refused.

* `Money.parse/2` reads Dutch "€ 5,-" as 5, not -5, and reads "CHF 5.–", "CHF 1’234.56", "−1 234,56 kr" and "-CHF 1,234.56", which it refused. Thanks to @rubas for the reports in #208 and #209.

* `Money.to_string/2` given a `Localize.Number.Format.Options` struct formats a whole amount instead of raising, and returns `{:error, {Money.FormatError, message}}` when the struct was validated for a different currency, or without one, rather than formatting the money with that other currency's symbol. Thanks to @rubas for the fix in #207.

* `Money.sum/1` and `Money.sum!/1` no longer look up exchange rates when every money is in the same currency, and the `Money.ExchangeRates.Retriever` lookup functions return the "not running" error instead of exiting the caller when the retriever has stopped before the call. Thanks to @rubas for the fix in #210.

* Exchange rates errors are always `{:error, {module, message}}`: the Open Exchange Rates missing `app_id` error, a bare or other reason from a custom API module, and an invalid date given to `Money.ExchangeRates.Retriever.historic_rates/2,3` (previously `{:error, :invalid_date}`, or a raise for non-integer fields) now return `Money.ExchangeRateError` tuples. The retriever, `Money.ExchangeRates`, cache and API behaviour specs, and `Money.Subscription.Change`'s `credit_period_ends`, now describe what is returned; thanks to @lukaszsamson for #211.

## Money v6.2.1

This is the changelog for Money v6.2.1 released on August 4th, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* `Money.round/2` and `Money.from_integer/2` no longer crash for currencies whose `:iso_digits` is `nil` (such as historic currencies like `:BGN`); they now fall back to the currency's `:digits`. Thanks to @vorce for the report and fix in #205.

## Money v6.2.0

This is the changelog for Money v6.2.0 released on July 31st, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* The bundled `Money.ExchangeRates.Cache.Ets` and `Money.ExchangeRates.Cache.Dets` now key their storage by the retriever's `:name`, so multiple named retrievers can share one `cache_module` without overwriting each other's rates. The `Money.ExchangeRates.Cache` behaviour gains cache-aware callback arities (`init/1`, `latest_rates/1`, `store_latest_rates/3`, and so on) while the earlier module-wide arities remain supported but deprecated. Thanks to @Wigny for the contribution in #203.

* Supports `localize ~> 1.0`. `Money.Subscription.Plan.to_string/2` now selects the unit width with Localize's `:format` option (`:long`, `:short` or `:narrow`); the former `:style` option keeps working as an undocumented, deprecated alias for `:format`.

* Locale and currency errors originating in `localize` are returned as their structured exception structs (for example `%Localize.InvalidLocaleError{locale_id: ...}`) with semantic fields and lazily localized messages, and the bang functions re-raise them as-is. Public function specs now document this shape as `{:error, Exception.t()}` alongside the `{:error, {module, message}}` tuples used for Money's own errors.

* `Money.new/3` and `Money.to_string/2` now validate a `:locale` option with `Localize.validate_locale/1`, so an invalid locale is reported as the cause rather than a generic error.

* All public functions now carry typespecs, improving dialyzer results for downstream projects.

* Function documentation now uses a uniform heading style with `### Returns` sections throughout the public API.

* `Money.mult/2`, `mult!/2`, `div/2` and `div!/2` are specified with a new public `t:Money.multiplier/0` type (`number() | Decimal.t()`) instead of a type belonging to an internal Localize module, so the published documentation links it rather than referring to a hidden module.

### Bug Fixes

* `Money.spread/2`, `Money.to_integer_exp/1` and `Money.Subscription.change_plan/3` now return an error tuple instead of raising `FunctionClauseError` when a money's currency can no longer be resolved (for example a runtime-registered custom currency after the currency store restarts).

* An exception raised by a configured exchange rates API module no longer crashes `Money.ExchangeRates.Retriever`; previously a deterministic decode failure could put the retriever into a restart-and-refetch loop that exhausts the supervisor and stops the host application. An exception raised by a callback module is logged and the successfully retrieved rates are kept.

* `Money.new!/3` now raises when the underlying error is an exception struct rather than returning the error tuple.

* Removed an unreachable and self-recursive `Money.new!/3` clause that failed compilation under `decimal` 3.1 with `--warnings-as-errors`.

* Corrected the `change_plan requires the option` error message.

* Fix the README localize configuration examples to use `:supported_locales` in place of the deprecated and ignored `:preload_locales`, and note `mix localize.download_locales` for build-time cache pre-population. Thanks to @kayuapi for the PR. Closes #204.

## Money v6.1.1

This is the changelog for Money v6.1.1 released on July 4th, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix a `{:badmap, nil}` crash in `Money.ExchangeRates.Retriever` on startup when the exchange rates service is added directly to a supervision tree. `Money.ExchangeRates.config/0` now loads the configured `:api_module` before checking for its optional `init/1` callback, so `:retriever_options` is populated even when the module has not yet been loaded. Thanks to @Terbium-135 for the report. Closes #202.

* `Money.Subscription` now loads a caller-supplied calendar module before checking for `months_in_year/1`, so a custom calendar that has not yet been loaded is used correctly rather than silently falling back to a 12-month year. This is the same `function_exported?/3`-before-load defect fixed for the exchange rates configuration.

## Money v6.1.0

This is the changelog for Money v6.1.0 released on July 4th, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* `Money.ExchangeRates.Retriever` can now be added directly to a supervision tree as a child spec, and multiple named retrievers can run concurrently, each with its own `:api_module`, `:cache_module` and configuration. `Money.ExchangeRates.Supervisor` and the `:auto_start_exchange_rate_service` config key are deprecated but still functional.

* Custom and private currencies declared in the `:custom_currencies` configuration can now be used in compile-time positions such as module attributes, by the `~M` sigil and `Money.new/2`. `Money.validate_currency/2` treats the configuration as a validation source, which is readable at compile time even though the currency store is not yet running. Closes #195.

* `Money.Application.register_custom_currencies/0` is now documented as an escape hatch for re-applying the `:custom_currencies` configuration to an already-running store, and ignores malformed configuration entries (logging them) instead of raising.

### Bug Fixes

* Custom and private currencies declared in `:custom_currencies` can now be used in compile-time positions such as module attributes, the `~M` sigil and `Money.new/2`, and the `~M` sigil now accepts custom currency codes of 3 to 10 characters. Thanks to @etareduction for the detailed report and collaboration. Closes #195.

* The `~M` sigil now accepts custom currency codes of 3 to 10 characters, matching what `Money.Currency.new/2` accepts, rather than only the 3 characters of an ISO 4217 code. A custom currency such as `~M[100]QFF1` previously raised `no function clause matching in Money.Sigil.sigil_M/2`.

* The `~M` sigil now raises a clearer error when given an unregistered custom or private currency, distinguishing a currency that is simply not yet registered from one used in a compile-time position (such as a module attribute) where runtime-registered currencies are never available.

* `Money.ExchangeRates.HTTP` now creates its shared `:etag_cache` table race-safely, preventing a crash when multiple named retrievers issue their first request concurrently.

* `Money.ExchangeRates.Retriever.config/1` and `reconfigure/2` now return `{:error, reason}` when the retriever is not running instead of exiting.

* `Money.to_string/2` now formats custom and private currencies registered with `Money.Currency.new/2` by passing the stored `Localize.Currency` struct to the formatter rather than an atom code that `Localize.Currency` cannot resolve. ISO 4217 currencies continue to use locale-aware resolution.

* Validating an unknown currency code (via `Money.new/2`, `Money.validate_currency/2`, `Money.Currency.currency_for_code/1` or the `~M` sigil) no longer converts the code to an atom, closing an atom-table exhaustion vector when codes originate from untrusted input. Unknown codes are now reported exactly as supplied, so a binary code appears quoted in the error rather than as an atom.

* Currencies declared in the `:custom_currencies` configuration are now registered by `Money.Currency.Store` as it starts, so they are restored automatically if the store is restarted by its supervisor rather than being lost. Currencies added at runtime with `Money.Currency.new/2` remain runtime-only and are not restored after a restart.

## Money v6.0.0

This is the changelog for Money v6.0.0 released on May 8th, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

## Enhancements

* Supports `Decimal` version 3.0.0.

## Money v6.0.0-rc.0

This is the changelog for Money v6.0.0 released on April 2nd, 2026. For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

This is a major release that replaces the `ex_cldr` family of dependencies with the new `localize` package. See the [Migration from 5.x to 6.0](#migration-from-5x-to-60) section in the README for upgrade instructions.

### Breaking Changes

* The `ex_cldr`, `ex_cldr_numbers`, and `ex_cldr_units` dependencies have been replaced by `localize`.

* The CLDR backend system has been removed entirely. There is no longer a need to define a backend module (e.g. `MyApp.Cldr`) or configure `use Cldr, providers: [Money]`. The `Money.Backend` module has been deleted.

* The `:backend` option has been removed from all public functions including `Money.new/3`, `Money.to_string/2`, `Money.parse/2`, and `Money.localize/2`. Locale resolution now uses `Localize.get_locale/0` by default.

* The `Money.default_backend!/0` and `Money.default_backend/0` functions have been removed.

* The `Money.cldr_backend_provider/1` callback has been removed.

* The configuration keys `default_cldr_backend` (in `:ex_money`) and `default_backend` (in `:ex_cldr`) are no longer used.

* Error messages from currency validation have changed. For example, `"The currency :ZZZ is unknown"` is now `"The currency :ZZZ is not known."` (the message comes from `Localize.UnknownCurrencyError`).

* `gringotts` support is removed.

* Currency lists returned by `Money.Currency.known_current_currencies/0`, `Money.Currency.known_historic_currencies/0`, and `Money.Currency.known_tender_currencies/0` have been updated to reflect newer CLDR data. Some currencies have moved between current and historic status.

### Enhancements

* All CLDR functionality is now provided by the single `localize` package, simplifying the dependency tree and removing the need for compile-time backend configuration.

* Custom currencies are now managed in `ex_money` rather than `localize`. See `Money.Currency.new`.

* Locale management is now handled at runtime via `Localize.get_locale/0` and `Localize.put_locale/1`, consistent with how `Gettext` manages locales.

* `digital_token` is now an explicit optional dependency rather than a transitive dependency through `ex_cldr`.

* The `Money.Subscription.Plan.to_string/2` function now uses `Localize.Unit` for compound currency-per-unit formatting.

### Migration from 5.x

See the [Migration from 5.x to 6.0](#migration-from-5x-to-60) section in the README for detailed upgrade instructions.

## Money v5.24.2

This is the changelog for Money v5.24.2 released on January 30th, 2026.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix deprecated map.field notation in `Money.parse_decimal/4`. Thanks to @oliver-kriska for the PR. Closes #191.

## Money v5.24.1

This is the changelog for Money v5.24.1 released on January 20th, 2026.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fixes casting a binary currency code that is both a valid ISO4217 currency code and a valid digital currency short code (for example, "TRY"). Precedence is given to returning the ISO4217 code (this was not the case in v5.24.0).

## Money v5.24.0 (deprecated and retired)

This is the changelog for Money v5.24.0 released on January 18th, 2026.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fixes compile warnings on Elixir 1.20.

* Fix examples in README.md to align with the current `inspect/2` output. Thanks very much to @carlgleisner for the PR (and apologies for the long delayed merge). Closes #188.

### Enhancements

* Add `Money.spread/3` to proportionally allocate (that is, spread) a money amount amongst a list of amounts or integers. Thanks to @jdewar for the PR and great patience. Closes #175.

* Add support for custom currency codes. A custom currency code is created with `Cldr.Currency.new/2` and is distinguised from an ISO4217 code by being at least 4 characters long (ISO4217 codes are always 3 characters long). The first character must be a Latin alphabetic character. The additional characters must be Latin alphanumeric characters.

## Money v5.23.0

This is the changelog for Money v5.23.0 released on January 15th, 2026.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds `Money.sum!/2`. Thanks to @andreas-ementio for the PR. Closes #187.

## Money v5.22.0

This is the changelog for Money v5.22.0 released on August 15th, 2025.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds `Money.Subscription.Plan.to_string/2` to return a localized string representation of a subscription plan. The implementation is conditional on [ex_cldr_units](https://hex.pm/packages/ex_cldr_units) being configured as a dependency in `mix.exs` and `Cldr.Unit` being added as a provider in the CLDR backend module. Thanks to @peaceful-james for the suggestion. Closes #186.

## Money v5.21.0

This is the changelog for Money v5.21.0 released on March 30th, 2025.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Add `JSON.Encoder` implementation to support serializing money types with Elixir's JSON module. Thanks to @jfpedroza for the PR. Closes #182.

## Money v5.20.0

This is the changelog for Money v5.20.0 released on March 18th, 2025.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Soft Deprecation

* The option `:fractional_digits` for `Money.from_integer/3` has been deprecated in favour of `:currency_digits` for consistency with `Money.round/2` and functions in [ex_cldr_numbers](https://hex.pm/packages/ex_cldr_numbers). `:fractional_digits` will continue to be supported for an indefinite period.

### Bug Fixes

* Ensure `Money.split/3` always returns a remainder that is greater than or equal to 0. Thanks to @jdewar for the report and @coladarci, @Wigny for their collaboration. Closes #173.

* Allow a [non-breaking-space](https://en.wikipedia.org/wiki/Non-breaking_space) to be part of a number string. Some locales (like `en-ZA`) will format numbers with a nbsp when using standard separators for that locale.

* Fix documentation for `Money.ExchangeRates` replacing `:exchange_rate_service` with `:auto_start_exchange_rate_service`. Thanks to @cw789 for the PR. Closes #174.

### Enhancements

* Update to [CLDR 47](https://cldr.unicode.org/downloads/cldr-47) data including update to ISO 4217 currency information.

* Support passing rounding options to `Money.split/3`.

## Money v5.19.2

This is the changelog for Money v5.19.2 released on February 13th, 2025.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix using Elixir 1.18's JSON module in `ex_money` (specifically decoding exchange rates). Thanks to @allenwyma and @maikelthedev for the report. Closes #176.

* Document `currency_symbol: :none` option for `Money.to_string/2`. This option formats the money amount without a currency symbol. This may be useful for UI forms that separate the currency and the amount for input. Requires [ex_cldr_numbers version 2.33.6](https://hex.pm/packages/ex_cldr_numbers/2.33.6) or later.

* Fix parsing money strings that contain trailing [RTL markers](https://en.wikipedia.org/wiki/Implicit_directional_marks). Requires [ex_cldr_currencies version 2.16.4](https://hex.pm/packages/ex_cldr_currencies/2.16.4) or later.

## Money v5.19.1

This is the changelog for Money v5.19.1 released on January 22nd, 2025.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fixes `Money.within/3` when `min` and `max` are the same. Thanks to @joewunderlich for the report. Closes #177.

## Money v5.19.0

This is the changelog for Money v5.19.0 released on January 1st, 2025.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Deprecations

* `Money.default_backend/0` is soft deprecated in favor of `Money.default_backend!/0` whose naming better expresses the side effect of an exception being raised if no default backend is configured.

### Bug Fixes

* Surface an error exception if, when starting the exchange rates service, no `Money.default_backend!/0` is configured.

## Money v5.18.0

This is the changelog for Money v5.18.0 released on September 18th, 2024.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds `min/2`, `max/2`, `min!/2`, `max!/2`, `clamp/3`, `clamp!/3`, `negate/1`, `negate!/1` and `within?/3`.

## Money v5.17.2

This is the changelog for Money v5.17.2 released on September 18th, 2024.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix implementation of `Money.exclude_protocol_implementation/1` for `Jason.Encoder`. Thanks to @wkirschbaum for the PR. Closes #171.

### Enhancements

* Add  `Money.exclude_protocol_implementation/1` for `String.Chars`. Thanks to @wkirschbaum for the PR. Closes #172.

## Money v5.17.1

This is the changelog for Money v5.17.1 released on September 6th, 2024.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Update `poison` optional dependency to allow `~> 6.0`.

* Update `stream_data` test dependency to `~> 1.0`.

### Enhancements

* Improve specs and broaden dialyzer configuration.

## Money v5.17.0

This is the changelog for Money v5.17.0 released on May 28th, 2024.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fixes warnings on Elixir 1.17.

## Money v5.16.1

This is the changelog for Money v5.16.1 released on April 23rd, 2024.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* `Money.sum/2` default exchange rates is always `%{}` even if the exchange rate server is not running. Thanks to @haste for the report. Closes #168.

## Money v5.16.0

This is the changelog for Money v5.16.0 released on April 21st, 2024.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* When parsing numbers, use the localized number system separators where they exist. Thanks to @pshoukry for the report. Closes #167.

* Surface errors when starting the exchange rates retriever. Thanks to @danschultzer for the PR. Closes #165.

### Enhancements

* Update to [CLDR 45.0](https://cldr.unicode.org/index/downloads/cldr-45) data.

* Return structured errors for `Money.ExchangeRates.latest_rates/0`, `Money.ExchangeRates.historic_rates/1`, `Money.ExchangeRates.last_updated/0` and `Money.ExchangeRates.latest_rates_available?/0` when the exchange rates retrieval process is not running.

## Money v5.15.4

This is the changelog for Money v5.15.4 released on March 1st, 2024.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix exchange rate conversions for digital tokens. Thanks much to @ddanschultzer for the PR. Closes 164.

### Enhancements

* Format the exchange rate retrieval interval used in the init message using the default `cldr` backend configured for `:ex_money`.

## Money v5.15.3

This is the changelog for Money v5.15.3 released on January 4th, 2024.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Add `or ~> 4.0` for `:phoenix_html` dependency. Thanks to @wkirschbaum for the PR. Closes #161.

## Money v5.15.2

This is the changelog for Money v5.15.2 released on November 3rd, 2023.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix compilation warnings on doctests on Elixir 1.16.

## Money v5.15.1

This is the changelog for Money v5.15.1 released on October 10th, 2023.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fixes the exchange rate retriever, removing the double retrieval loop.  Thanks to @dbernheisel for the report. Closes #152.

## Money v5.15.0

This is the changelog for Money v5.15.0 released on July 24th, 2023.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds an option `:no_fraction_if_integer` to `Money.to_string/2`. If `truthy` this option will set `fractional_digits: 0` if `money` is an integer value. This may be helpful in cases where integer money amounts such as `Money.new(:USD, 1234)` should be formatted as `$1,234` rather than `$1,234.00`.

## Money v5.14.1

This is the changelog for Money v5.14.1 released on July 23rd, 2023.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix `Logger.warn/1` warnings by moving to `Logger.warning/1`.

* Fix failing test case.

## Money v5.14.0

This is the changelog for Money v5.14.0 released on April 29th, 2023.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds `Money.integer?/1` to return a boolean indicatng if a money amount is an integer value (ie has no significant fractional digits).

## Money v5.13.0

This is the changelog for Money v5.13.0 released on April 28th, 2023.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Updates to [ex_cldr version 2.37.0](https://hex.pm/packages/ex_cldr/2.37.0) which includes data from [CLDR release 43](https://cldr.unicode.org/index/downloads/cldr-43)

* Tests now assume Decimal ~> 2.0 since the `Inspect` protocol implementation now emits executable code examples.

## Money v5.12.4

This is the changelog for Money v5.12.4 released on March 30th, 2023.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.12.4` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.25` or later.

### Bug Fixes

* Delegates http requests (used in exchange rates retrieval) to `Cldr.Http.get_with_headers/2`. This centralizes all HTTP get requests for all `ex_cldr_*` libraries to this one function which can then be reviewed and managed for security concerns.

## Money v5.12.3

This is the changelog for Money v5.12.3 released on October 13th, 2022.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.12.3` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.25` or later.

### Bug Fixes

* Fix `NaN` and `Inf` amount detection to be compatible with Decimal 1.x and 2.x. Thanks to @Lostkobrakai for the PR. Closes #144.

## Money v5.12.2

This is the changelog for Money v5.12.2 released on October 13th, 2022.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.12.2` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.25` or later.

### Bug Fixes

* Don't create "NaN" or "Inf" valued Money structs. Thanks for @coladarci for the report. Closes #143.

## Money v5.12.1

This is the changelog for Money v5.12.1 released on August 27th, 2022.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.12.1` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.25` or later.

### Bug Fixes

* Removes compile-time warnings for Elixir 1.14 (use `Application.compile_env/2`, not `Application.get_env/2`)

## Money v5.12.0

This is the changelog for Money v5.12.0 released on June 8th, 2022.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.12.0` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.25` or later.

### Enhancements

* Add `Money.localize/2` to convert a money amount into the currency in affect for the given locale.

## Money v5.11.0

This is the changelog for Money v5.11.0 released on May 14th, 2022.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.11.0` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.25` or later.

### Enhancements

* Adds support for [ISO 24165 Digital Tokens (crypto currency)](https://www.iso.org/standard/80601.html). Digital Token-based money behaves the same as currency-based money with the following exceptions due to limited data availability:

  * Digital token names are not localized (there is no localised data available in CLDR)
  * Digital token names are not pluralized (also because there is no localised data available)
  * Digital token amounts are never rounded (there is no data available to standardise on rounding rules or the number of fractional digits to round to)

## Money v5.10.0

This is the changelog for Money v5.10.0 released on April 6th, 2022.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.10.0` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.25` or later.

### Enhancements

* Add `Money.zero?/1`, `Money.positive?/1` and `Money.negative?/1`. Thanks to @emaiax for the PR.

* Update [CLDR](https://cldr.unicode.org) to [release 41](https://cldr.unicode.org/index/downloads/cldr-41) in [ex_cldr version 2.28.0](https://hex.pm/packages/ex_cldr/2.28.0) and [ex_cldr_numbers 2.26.0](https://hex.pm/packages/ex_cldr_numbers/2.26.0).

## Money v5.9.0

This is the changelog for Money v5.9.0 released on February 21st, 2022.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.9.0` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.25` or later.

### Enhancements

* Updates to [ex_cldr version 2.26.0](https://hex.pm/packages/ex_cldr/2.26.0) and [ex_cldr_numbers version 2.25.0](https://hex.pm/packages/ex_cldr_numbers/2.25.0) which use atoms for locale names and rbnf locale names. This is consistent with other elements of `t:Cldr.LanguageTag` where atoms are used when the cardinality of the data is fixed and relatively small and strings where the data is free format.

* Adjusts the output of `Money.inspect/2` to be executable code. Instead of `#Money<:USD, 100>` the output will be `Money.new(:USD, "100")`. This improved developer experience by allowing for copy/paste of `inspect/2` results into `iex`. It is also in line with similar changes being made in `elixir`, `Decimal` and others.

* Add documentation for `:currency_symbol` option for `Money.to_string/2`. Although its an option that is passed through to `Cldr.Number.to_string/3`, its very relevant to `t:Money` formatting.

## Money v5.8.0

This is the changelog for Money v5.8.0 released on January 31st, 2022.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.8.0` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.23` or later.

### Enhancements

* Adds configuration option `:exclude_protocol_implementations` to omit generating implementations for one or more protocols from the list `Jason.Encoder`, `JSON.Encoder`, `Phoneix.HTML.Safe` and `Gringotts.Money`. Thanks to @jgough-playoxygen for the [suggestion](https://elixirforum.com/t/cldr-number-custom-formatter/45520).

## Money v5.7.4

This is the changelog for Money v5.7.4 released on December 23rd, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.7.4` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.23` or later.

### Bug Fixes

* Fix `Money.to_integer_exp/1` when `t:Money` has a negative amount.  Thanks to @hamptokr for the report and the PR.

## Money v5.7.3

This is the changelog for Money v5.7.3 released on December 19th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.7.3` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.23` or later.

### Bug Fixes

* Fixes retrieving exchange rates on OTP releases before OTP 22.  Thanks to @fbettag for the report, collaboration and patience.

## Money v5.7.2

This is the changelog for Money v5.7.2 released on December 17th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.7.2` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.23` or later.

### Bug Fixes

* Fix spec for `Money.from_integer/3`. Thanks to @jdewar for the report.

### Enhancements

* Support a `:fractional_digits` option for `Money.from_integer/3` and improve the documentation.

## Money v5.7.1

This is the changelog for Money v5.7.1 released on December 8th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

**Note** `ex_money 5.7.1` is supported on Elixir 1.10 and later versions only. It also requires `ex_cldr_numbers 2.23` or later.

### Bug Fixes

* Fix dialyzer warnings on Elixir 1.12 and 1.13

* Replace `use Mix.Config` with `import Config` in configuration files since the former is deprecated.

## Money v5.7.0

This is the changelog for Money v5.7.0 released on October 28th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Updates to support [CLDR release 40](https://cldr.unicode.org/index/downloads/cldr-40) via [ex_cldr version 2.24](https://hex.pm/packages/ex_cldr/2.24.0)

### Deprecations

* Don't call deprecated `Cldr.Config.get_locale/2`, use `Cldr.Locale.Loader.get_locale/2` instead.

## Money v5.6.0

This is the changelog for Money v5.6.0 released on August 31st, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds `Money.to_currency_code/1` to return the currency code part of a `t:Money`. Thanks to @Adzz for the proposal. Closes #130.

## Money v5.5.5

This is the changelog for Money v5.5.5 released on August 15th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Allow either `phoenix_html` version 2.x or 3.x. Thanks to @seantanly for the PR. Closes #129.

## Money v5.5.4

This is the changelog for Money v5.5.4 released on June 17th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Support `t:Cldr.Number.Format.Options` as an argument to `Money.to_string/2`.  Thanks to @jeroenvisser101 for the PR. Closes #127.

## Money v5.5.3

This is the changelog for Money v5.5.3 released on May 7th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fixes parsing money when a currency string has a "." in it such as "kr.". Thanks for the report to @Doerge. Closes #125.

## Money v5.5.2

This is the changelog for Money v5.5.2 released on April 14th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix exception message when describing the requirement for a default backend configuration. Thanks to @holandes22 for the report. Closes #124.

## Money v5.5.1

This is the changelog for Money v5.5.1 released on February 18th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix formatting a `t:Money` that has no `:format_options` key. That can happen if re-hydrating a `t:Money` using `:erlang.binary_to_term/1` from an older version of `ex_money` that doesn't have the `:format_options` key in the struct.  Thanks to @coladarci. Fixes #123.

## Money v5.5.0

This is the changelog for Money v5.5.0 released on February 10th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds format options to `t:Money` to allow per-money formatting options to be applied with the `String.Chars` protocol. Thanks to @morinap for the feature request.

* Adds `Money.put_format_options/2`

## Money v5.4.1

This is the changelog for Money v5.4.1 released on January 7th, 2021.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Update `stream_data` to remove stacktrace warning

* Use `Cldr.default_backend!/0` instead of deprecated `Cldr.default_backend/0` in tests. Closes #120. Thanks to @darwintantuco.

## Money v5.4.0

This is the changelog for Money v5.4.0 released on November 1st, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Add support for [CLDR 38](http://cldr.unicode.org/index/downloads/cldr-38)

## Money v5.3.2

This is the changelog for Money v5.3.2 released on September 30th, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix docs for `Money.div!/2`

* Update `cldr_utils` which implements a shim for `Decimal` to support both version `1.9` and `2.0`.

## Money v5.3.1

This is the changelog for Money v5.3.1 released on September 26th, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Support `nimble_parsec` versions that match `~> 0.5 or ~> 1.0`

## Money v5.3.0

This is the changelog for Money v5.3.0 released on September 5th, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix parsing money amounts to use Unicode definition of whitespace (set `[:Zs:]`). Thanks to @Sanjibukai for the report.

### Enhancements

* Add `Money.sum/2` to sum a list of `Money`, converting them if required.

## Money v5.2.1

This is the changelog for Money v5.2.1 released on June 23rd, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Configure the `Money.Application` supervisor via the arguments to `Money.Application.start/2` and configure defaults in `mix.exs`. This permits different restart strategies and names.

* Add `Money.ExchangeRates.Supervisor.default_supervisor/0` to return the name of the default supervisor which is `Money.Supervisor`

* Change `Money.ExchangeRates.Supervisor.stop/0` to become `Money.ExchangeRates.Supervisor.stop/{0, 1}` allowing the supervisor name to be passed in. The default is `Money.ExchangeRates.Supervisor.default_supervisor/0`

### Bug Fixes

* Add back the name of the Application supervisor, `Money.Supervisor`. Thanks for the report of the regression to @jeroenvisser101. Fixes #117.

## Money v5.2.0

This is the changelog for Money v5.2.0 released on May 30th, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds a configuration option `:verify_peer` which is a boolean that determines whether to verify the client certificate for any exchange rate service API call. The default is `true`. This option should not be changed without a very clear understanding of the security implications. This option will remain undocumented but supported for now.

### Bug fixes

* Handle expired certificate errors on the exchange rates API service and log them. Thanks to @coladarci. Fixes #116

## Money v5.1.0

This is the changelog for Money v5.1.0 released on May 26th, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Extract default currency from locale when calling `Money.parse/2` on a money string. The updated docs now say:

  * `:default_currency` is any valid currency code or `false`
    that will used if no currency code, symbol or description is
    indentified in the parsed string. The default is `nil`
    which means that the default currency associated with
    the `:locale` option will be used. If `false` then the
    currency assocated with the `:locale` option will not be
    used and an error will be returned if there is no currency
    in the string being parsed.

* Add certificate verification for exchange rate retrieval

## Money v5.0.2

This is the changelog for Money v5.0.2 released on April 29th, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Update the application supervisor spec

## Money v5.0.1

This is the changelog for Money v5.0.1 released on January 28th, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Make `nimble_parsec` a required dependency since it is required for parsing money amounts. Thanks to @jonnystoten for the report.

## Money v5.0.0

This is the changelog for Money v5.0.0 released on January 21st, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Breaking changes

* Elixir 1.10 introduces semantic sorting for stucts that depends on the availability of a `compare/2` function that returns `:lt`, `:eq` or `:gt`.  Therefore in this release of `ex_money` the functions `compare/2` and `compare!/2` are swapped with `cmp/2` and `cmp!/2` in order to conform with this expectation. Now `compare/2` will return `:eq`, `:lt` or `:gt`. And `cmp/2` return `-1`, `0` or `1`.

* Deprecate `Money.reduce/1` in favour of `Money.normalize/1` to be consistent with `Decimal` versions `1.9` and later.

It is believed and tested that `Money` version `5.0.0` is compatible with all versions of `Decimal` from `1.6` up to the as-yet-unreleased `2.0`.

### Support of Elixir 1.10 Enum sorting

From Elixir verison `1.10.0`, several functions in the `Enum` module can use the `Money.compare/2` function to simplify sorting. For example:

```
iex> list = [Money.new(:USD, 100), Money.new(:USD, 200)]
[#Money<:USD, 100>, #Money<:USD, 200>]
iex> Enum.sort list, Money
[#Money<:USD, 100>, #Money<:USD, 200>]
iex> Enum.sort list, {:asc, Money}
[#Money<:USD, 100>, #Money<:USD, 200>]
iex> Enum.sort list, {:desc, Money}
[#Money<:USD, 200>, #Money<:USD, 100>]
```
**Note that `Enum.sort/2` will sort money amounts even when the currencies are incompatible. In this case the order of the result is not predictable. It is the developers responsibility to filter the list to compatible currencies prior to sorting. This is a limitation of the `Enum.sort/2` implementation.**

### Notes on Decimal version support

* `ex_money` version `5.0.0` is compatible with `Decimal` versions from `1.6` onwards. In `Decimal` version `2.0` the same changes to `compare/2` and `cmp/2` will occur and in `Decimal` version `1.9`, `Decimal.cmp/2` is deprecated.  `ex_money` version `5.0.0` detects these different versions of `Decimal` and therefore remains compatability with `Decimal` back to version `1.6`.

## Money v4.4.2

This is the changelog for Money v4.4.2 released on January 2nd, 2020.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Remove calls to `Code.ensure_compiled?/1` since it is deprecated in Elixir 1.10. Use instead `Cldr.Config.ensure_compiled?/1` which is added as a private API in `Cldr` version 2.12.0. This version of `Cldr` now becomes the minimum version required.

* Remove spurious entries in `.dialyzer_ignore_warnings` - no entries are required and dialyzer is happy.

## Money v4.4.1

This is the changelog for Money v4.4.1 released on November 10th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fixes money parsing error. Thanks to @Doerge. Closes #112.

## Money v4.4.0

This is the changelog for Money v4.4.0 released on November 6th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Breaking Change

* `Money.parse/2` until this release supported the `:currency_filter` option. It allowed for currencies to be filtered based upon their attributes (`:all`, `:current`, `:historic`, `:tender`, `:annotated`). When multiple attributes were passed in a list, a currency had to meet all of these attributes. From this release onwards, multiple attributes items are `or`ed, not `and`ed. It is expected this option is used extremely rarely and therefore of limited impact.

### Enhancements

* `Money.parse/2` now includes the option `:default_currency` which allows for parsing a number only (without a currency code) and it will be tagged with the `:default_currency`.
```elixir
  iex> Money.parse("100")
  {:error,
   {Money.Invalid,
    "A currency code, symbol or description must be specified but was not found in \"100\""}}
  iex> Money.parse("100", default_currency: :USD)
  #Money<:USD, 100>
```

* Add `:only` and `:except` options to `Money.parse/2` to specify which currency codes or currency attributes are permitted.  `:only` and `:except` replace the option `:currency_filter` which is now deprecated. If provided, `:currency_filter` is interpreted as `:only`. An example:
```elixir
  iex> Money.parse("100 usd", only: :current, except: :USD)
  {:error,
   {Money.UnknownCurrencyError,
    "The currency \"usd\" is unknown or not supported"}}
```

* `Money.parse/2` now supports negative money amounts.
```elixir
  iex> Money.parse("chf -100")
  #Money<:CHF, -100>

  iex> Money.parse("(chf 100)")
  #Money<:CHF, -100>
```
* The money parser has been rewritten using [nimble_parsec](https://hex,pm.packages/nimble_parsec)

## Money v4.3.0

This is the changelog for Money v4.3.0 released on September 8th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds a `Money` backend in the same spirit as other libraries that leverge [ex_cldr](https://hex,pm/packages/ex_cldr). Thanks to @Lostkobrakai. Closes #108. All of the functions in the `Money` module may also be called on a backend module `<backend>.Money.fun` without having to specify a backend module since this is implicit.

### Bug Fixes

* `Money.new!/3` replaces `Money.new!/2` to accept options. Thanks to @Lostkobrakai. Closes #109.

## Money v4.2.2

This is the changelog for Money v4.2.2 released on September 7th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Use `Keyword.get_lazy` when the default is `Cldr.default_backend/0` to avoid exceptions when no default backend is configured. Thanks to @Lostkobrakai. Closes #108.

## Money v4.2.1

This is the changelog for Money v4.2.1 released on September 2nd, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fixes parsing of money amount that have a single digit amount. Closes #107.  Thanks to @njwest

## Money v4.2.0

This is the changelog for Money v4.2.0 released on 21 August, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Move the `Money.Migration` module to [ex_money_ecto](https://hex.pm/packages/ex_money_sql) where it belongs

### Enhancements

* `Money.default_backend/0` will now either use the backend configured under the `:default_cldr_backend` key of `ex_money` or `Cldr.default_backend/0`. In either case an exeption will be raised if no default backend is configured.

## Money v4.1.0

This is the changelog for Money v4.1.0 released on July 13th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds `Money.abs/1`. Thanks to @jeremyjh.

* Improve `@doc` consistency using `## Arguments` not `## Options`.

## Money v4.0.0

This is the changelog for Money v4.0.0 released on July 8th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Breaking Changes

* Functions related to the serialization of money types have been extracted to the library [ex_money_sql](https://hex.pm/packages/ex_money_sql).  For applications using the dependency `ex_money` that *do not* require serialization no changes are required.  For applications using serialization, the dependency should be changed to `ex_money_sql` (which in turn depends on `ex_money`).

* Supports Elixir 1.6 and later only

## Money v3.4.4

This is the changelog for Money v3.4.4 released on June 2nd, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Supports passing an `Cldr.Number.Formation.Options.t` as alternative to a `Keyword.t` for options to `Money.to_string/2`.  Performance is doubled when using pre-validated options which is useful if formatting is being executed in a tight loop.

An example of this usage is:

```elixir
  iex> money = Money.new(:USD, 100)

  # Apply any options required as a keyword list
  # Money will take care of managing the `:currency` option
  iex> options = []

  iex> {:ok, options} = Cldr.Number.Format.Options.validate_options(0, backend, options)
  iex> Money.to_string(money, options)
```

The `0` in `validate_options` is used to determine the sign of the amount because that can influence formatting - for example the accounting format often uses `(1234)` as its format.  If you know your amounts are always positive, just use `0`.

If the use case may have both positive and negative amounts, generate two option sets (one with the positive number and one with the negative).  Then use the appropriate option set.  For example:

```elixir
  iex> money = Money.new(:USD, 1234)

  # Add options as required
  # Money will take care of managing the `:currency` option
  iex> options = []

  iex> {:ok, positive_options} = Cldr.Number.Format.Options.validate_options(0, backend, options)
  iex> {:ok, negative_options} = Cldr.Number.Format.Options.validate_options(-1, backend, options)

  iex> if Money.cmp(money, Money.zero(:USD)) == :gt do
  ...>   Money.to_string(money, positive_options)
  ...> else
  ...>   Money.to_string(money, negative_options)
  ...> end
```

## Money v3.4.3

This is the changelog for Money v3.4.3 released on June 2nd, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Ensure `Money.to_string!/2` properly raises

* Add specs for `Money.to_string/2` and `Money.to_string!/2`

Thanks to @rodrigues for the report and PR.

## Money v3.4.2

This is the changelog for Money v3.4.2 released on April 16th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* `Money.put_fraction/2` now correctly allows setting the fraction to 0.

### Enhancements

* `Money.round/2` allows setting `:currency_digits` to an integer number of digits in addition to the options `:iso`, `:cash` and `:accounting`.  The default remains `:iso`.

* Improves the documentation for `Money.to_string/2`.

## Money v3.4.1

This is the changelog for Money v3.4.1 released on April 5th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix `README.md` markdown formatting error.  Thanks to @fireproofsocks for the report and @lostkobrakai for the fix.  Closes #99.

## Money v3.4.0

This is the changelog for Money v3.4.0 released on March 28th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Updates to [CLDR version 35.0.0](http://cldr.unicode.org/index/downloads/cldr-35) released on March 27th 2019 through `ex_cldr` version 2.6.0.

## Money v3.3.1

This is the changelog for Money v3.3.1 released on March 8th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix or silence dialyzer warnings

## Money v3.3.0

This is the changelog for Money v3.3.0 released on February 24th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Adds `Money.put_fraction/2`. This will set the fractional part of a money to the specified integer amount.  Examples:
```
  iex> Money.put_fraction Money.new(:USD, "2.49"), 99
  #Money<:USD, 2.99>

  iex> Money.put_fraction Money.new(:USD, "2.49"), 999
  {:error,
   {Money.InvalidAmountError, "Rounding up to 999 is invalid for currency :USD"}}
```

### Bug Fixes

* Parsing money strings now uses a more complete set of character definitions for decimal and grouping separators based upon the `characters.json` file of the "en" locale.

## Money v3.2.4

This is the changelog for Money v3.2.4 released on February 13th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Updates to [ex_cldr_currencies version 2.1.2](https://hex.pm/packages/ex_cldr_currencies/2.1.2) which correctly removes duplicate currency strings when the same string referred to different currency codes. See the [changelog](https://github.com/kipcole9/cldr_currencies/blob/v2.1.2/CHANGELOG.md) for further detail.

### Enhancements

* Adds a `:fuzzy` option to `Money.parse/2` that uses `String.jaro_distance/2` to help determine if the provided currency text can be resolved as a currency code.  For example:
```
  iex> Money.parse("100 eurosports", fuzzy: 0.8)
  #Money<:EUR, 100>

  iex> Money.parse("100 eurosports", fuzzy: 0.9)
  {:error,
   {Money.Invalid, "Unable to create money from \\"eurosports\\" and \\"100\\""}}
```

## Money v3.2.3

This is the changelog for Money v3.2.3 released on February 12th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Correctly parse money strings with unicode currency symbols like "€". Closes #95.  Thanks to @crbelaus.

## Money v3.2.2

This is the changelog for Money v3.2.2 released on February 10th, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Enhancements

* Improves parsing of money strings. Parsing now uses various strings that [CLDR](https://cldr.unicode.org) knows about.  Some examples:

```elixir
 iex> Money.parse "$au 12 346", locale: "fr"
 #Money<:AUD, 12346>
 iex> Money.parse "12 346 dollar australien", locale: "fr"
 #Money<:AUD, 12346>
 iex> Money.parse "A$ 12346", locale: "en"
 #Money<:AUD, 12346>
 iex> Money.parse "australian dollar 12346.45", locale: "en"
 #Money<:AUD, 12346.45>
 iex> Money.parse "AU$ 12346,45", locale: "de"
 #Money<:AUD, 12346.45>

 # Can also return the strings available for a given currency
 # and locale
 iex> Cldr.Currency.strings_for_currency :AUD, "de"
 ["aud", "au$", "australischer dollar", "australische dollar"]

 # Round trip formatting also seems to be ok
 iex> {:ok, string} = Cldr.Number.to_string 1234, Money.Cldr, currency: :AUD
 iex> Money.parse string
 #Money<:AUD, 1234.00>
```
## Money v3.2.1

This is the changelog for Money v3.2.1 released on February 2nd, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Added `Money.Ecto.Composite.Type.cast/1` and `Money.Ecto.Map.Type.cast/1` for a `String.t` parameter. When a `String.t` is provided, `cast/1` will call `Money.parse/2` to create the `Money.t`.

* `Money.new/3` now uses the current locale on the default backend if no locale or backend is specified. This means that `Money.Ecto.Composite.Type.cast/1` and `Money.Ecto.Map.Type.cast/1` will be parsed using the locale that has been set for the current process in the default backend. As a result, a simple `type=text` form field can be used to input a money type (currency code and amount in a single string) that can then be cast to a `Money.t`.

## Money v3.2.0

This is the changelog for Money v3.2.0 released on February 1st, 2019.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Correctly generate `migrations_path/1` function based upon whether `Ecto` is configured and which version

### Enhancements

* Adds `Money.parse/2` which will parse a string comprising a currency code and an amount. It will return a `Money.t` or an error.  This function may be helpful in supporting money input in HTML forms.

## Money v3.1.0

This is the changelog for Money v3.1.0 released on December 30th, 2018.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

### Bug Fixes

* Fix typo in `exchange_rates_retriever.ex`.  Thanks to @lostkobrakai.  Closes #91.

* Remove obsolete `cldr` compiler

* Changes the `sum` aggregate function for `money_with_currency` to be `STRICT` which means it handles `NULL` columns in the same way as the standard `SUM` function.  Thanks to @lostkobrakai.  Closes #88.

* Fixes documentation link errors

* Fix unhandled terminate typo error in exchange rates server. Thanks to @xavier. Closes #90.

## Money v3.0.0

This is the changelog for Money v3.0.0 released on November 23rd, 2018.  For older changelogs please consult the release tag on [GitHub](https://github.com/ex-money/money/tags)

The primary purpose of this release is to support ex_cldr version 2.0

### Breaking changes

* `Money.from_tuple/1` has been removed
* Uses [ex_cldr](https://hex.pm/packages/ex_cldr/2.0.0) version 2.  Please see [the changelog](https://github.com/kipcole9/cldr/blob/v2.0.1/CHANGELOG.md#migrating-from-cldr-1x-to-cldr-version-2x) for configuration changes that are required.
* Requires a default_cldr_backend to be configured in `config.exs`.  For example:
```
  config :ex_money,
    ...
    default_cldr_backend: MyApp.Cldr
  end
```
