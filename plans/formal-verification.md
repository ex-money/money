# Formal verification with Lynx

**Status:** in progress, 2026-12-24

This plan looks at where formal verification with José Valim's Lynx would pay off in ex_money, which is used with real money. It ranks Money's core functions by how much real-money correctness rests on them and proposes two first picks for Kip to choose from: cash and currency rounding (`Money.round/2`), and splitting a money into equal parts (`Money.split/3`). Surveying them turned up defects that a law would have caught, the most serious being that `Money.round/2` with `currency_digits: :cash` does not round to the nearest multiple of the increment for DKK and MRU. They are listed under "Defects found while surveying"; the double rounding, the `round/2`, `split/3` and `put_fraction/2` defects, the arithmetic raises and the `spread/3` defects are fixed for 6.5.0, and every candidate in the table except `Money.Financial` now has laws. A setup spike in this branch proves one law about `Money.compare/2`, so the environment, the dependency and the proof loop are known to work.

Since 6.6.0 `Money.round/2` rounds with `Localize.Currency.round/3`, so that rounding and formatting cannot differ (Kip, 2026-12-24, superseding the decision of 2026-12-16 that Money keeps its own). `Localize.Currency.rounding_terms/2` chooses the digits and the increment. `Money.Rounding.rounding_terms/2`, `currency_shaped?/1` and their two laws were removed. `Money.Rounding.round_decimal/4` and its laws remain, for `split/3`, `spread/3`, `to_integer_exp/2` and `Money.Proration`, and a test checks that it agrees with Localize.

## What Lynx is

Lynx proves properties of Erlang and Elixir programs in Lean 4. Version 0.3.1 is on hex (published 2026-12-13). The repository is [josevalim/lynx](https://github.com/josevalim/lynx), read here at commit `3b0c4f24` on `main` (after the `v0.3.1` tag at `668f2343`, with an unreleased 0.4.0-dev CHANGELOG section about ETS and server laws). The files read were `README.md`, the `Lynx` moduledoc in `lib/lynx.ex`, `CHANGELOG.md`, `Lean/modules.json`, `Lean/Lynx/Modules/Erlang/lists.lean` and `examples/deps/decimal.exs`. The setup and conventions follow Localize's `plans/formal-verification.md` on its `formal-verification` branch, which has proven rounding, digit and plural laws.

* **What it checks** — the compiled code itself. Lynx translates the BEAM of every function a law can reach, including Decimal, Localize and Elixir's standard library, into Lean definitions, and Lean's kernel checks the proofs. It is not a property tester.

* **How a property is written** — a `law` inside a `laws` block of a module that `use`s `Lynx.Case`. `requires:` is an Elixir expression for the input domain, `ensures:` an Elixir expression that must be `true`, and `proof:` a `~LEAN` sigil. People write and review the laws; proofs can be left to a coding agent, because Lynx refuses `sorry` and every axiom beyond Lean's standard three.

* **Totality comes free** — a law is only provable when the computation returns, so every `ensures:` law also proves that the function returns, without raising, for every input `requires:` admits. For a library that must never raise on its inputs, that is the most valuable part.

* **Embedding levels** — a function is `pure`, `apply`, `sequential` (process dictionary, references, `self()`) or `concurrent` (processes, ETS, `:persistent_term`). Sequential and concurrent laws run from a fresh runtime: an empty process dictionary and an empty `:persistent_term`.

* **Tools for existing code** — `cutoff &M.f/a` replaces a function the inputs must never reach (the proof must show they do not), `cutoff_impls` does the same for protocol implementations, and `termination_suffix` explains termination to Lean.

## When a proof beats a test

Money already has doctests and `stream_data` properties (`test/split_test.exs` and the three spread tests). They sample: the split property draws positive USD floats with up to seven fraction digits and 2 to 10 parts, so it never meets a cash increment, a currency with no fraction digits, a negative amount, or a 30-digit amount.

The currency table is finite and small: 306 codes in CLDR 49, of which five have a cash rounding increment (CAD 5, CHF 5, DKK 50, HUF 5 with no cash digits, MRU 20) and none has a non-cash increment. Rounding options are finite too: three named digit choices or an integer, and seven rounding modes. Amounts are not: every `Decimal`, of any size and exponent, positive or negative. So the pattern Localize uses fits Money exactly. The algorithm takes the currency as an argument; a law proves it for every currency that meets an invariant written as an ordinary Elixir predicate (digits are non-negative integers, increments are non-negative integers or `nil`); an ordinary ExUnit test runs the same predicate over all 306 CLDR currencies and over a custom currency, so the theorem and the shipped data meet in one predicate.

## The candidates

| Candidate | What rests on it | Property | Defect history |
|---|---|---|---|
| `Money.round/2` | Every cash total, `split/3`, `spread/3`, `to_integer_exp/2` | Exact: nearest multiple, digits kept, total | High: HUF crash and DKK digits in 6.4.0, double rounding found now |
| `Money.split/3` and `spread/3` | Bills, instalments, allocations | Exact: nothing lost, bounded remainder | Medium: three defects found now |
| `to_integer_exp/2` and `from_integer/3` | Payment gateways' minor units | Exact: reconstruction and round trip | Low |
| `add`, `sub`, `mult`, `div` | Everything | Exact within Decimal's precision | Context dependence found now |
| `Money.put_fraction/2` | Price endings | Exact since 6.5.0 | Four defects, fixed for 6.5.0 |
| `compare/2`, `cmp/2`, `equal?/2` | Ordering, `min`, `max`, `clamp` | Exact with integers since 6.5.0 | NaN and non-money raised, fixed for 6.5.0 |
| `to_currency/3` and `cross_rate/3` | Every conversion and cross-currency sum | One rounding since 6.5.0 | Bad rates converted or raised, fixed for 6.5.0 |
| `sum/2` | Totals | Exact in one currency since 6.5.0 | Raised for an empty list, non-money and an add error part-way, fixed for 6.5.0 |
| `Money.Subscription` credits | Plan changes part-way through an interval | Exact, one rounding since 6.6.0 | Rounded early, over the days of the wrong interval, fixed for 6.6.0 |
| `Money.Financial` | Interest and present value | Float rates and `:math.pow/2` | Out of scope |

`Money.round/2` ranks first because three other core functions call it and because rounding is where money is visibly gained or lost. `split/3` ranks second: its whole contract is conservation, which is what a law states and a sample cannot. The integer conversions are the boundary to card processors, and their laws are short once rounding is pure, so they come third. Arithmetic is mostly Decimal's correctness, and Money's own part, the currency check, is a few lines. `put_fraction/2` needs a rewrite before a law is worth writing. `Money.Financial` works in floats, which a law can only treat as opaque.

Parsing (now in Localize), formatting, exchange rates, retrievers, subscriptions' dates and the currency store are out of scope: they read locale data, call services, or run processes. A subscription's credit is arithmetic, in `Money.Proration` since 6.6.0, and is in scope.

## Defects found while surveying

All reproduced on this branch at `c2b7495` with Elixir 1.20.5 on OTP 29.2, Decimal 3.2.0 and Localize 1.12.1. The double rounding, the `round/2`, `split/3` and `put_fraction/2` defects, the arithmetic raises and the `spread/3` defects are fixed for 6.5.0.

### `Money.round/2`

* **Cash rounding rounds twice** — the amount is first rounded to the cash digits and then to the increment, so the increment step sees a value that may already sit on its tie. For an even increment (DKK 0.50, MRU 0.20, or a custom currency with `cash_round_nearest: 10`) the result is not the nearest multiple: DKK 1.749 gives 2.00 where 1.50 is nearer, DKK 1.251 gives 1.00 with the default `:half_even` where 1.50 is nearer, MRU 0.299 gives 0.40 where 0.20 is nearer, and MRU 0.101 gives 0.00. Odd increments (CAD, CHF, HUF) are not affected, because a value at their digits can never be a tie. Fixed for 6.5.0 (Kip, 2026-12-15): the amount is rounded once, straight to the multiple of the increment, with integer arithmetic; an exhaustive test over every CLDR cash currency, several custom increments and all seven rounding modes checks it against an exact rational reference.

* **It raises on inputs it accepts** — an unknown `:rounding_mode` raises `FunctionClauseError` from `Decimal.increment?/5`, a `:currency_digits` integer outside Decimal's exponent range (7000) raises `Decimal.Error`, ±Infinity raises `Decimal.Error`, and an amount wider than 34 digits raises `Decimal.Error` ("result has more digits than the precision"). The `@spec` promises a money or `{:error, …}`. Fixed for 6.5.0 (Kip, 2026-12-15): these return `{:error, …}`, as do options that are not a keyword list, a value that is not a money and a custom increment that is not a positive integer; `:currency_digits` is bounded to 0..6143 and amount exponents to 6144, and rounding uses integers alone, so wide amounts round exactly and the caller's context and traps cannot make it raise.

### `Money.split/3`

* **Zero parts raises** — `split(money, 0)` raises `Decimal.Error` (`division_by_zero`), though the `@spec` admits `non_neg_integer`. Negative parts are accepted and give a negative share. Fixed for 6.5.0: parts that are not a positive integer return `{:error, {ArgumentError, …}}`.

* **The remainder's sign is not defined for a negative money** — `split(USD -100, 3)` gives a remainder of -0.01 and `split(USD -200, 3)` gives +0.01. The retry with `:down` runs only when the remainder is negative, which for a negative money changes nothing. Fixed for 6.5.0 (Kip, 2026-12-15): the retry runs when the remainder's sign is the opposite of the money's, so the remainder always takes the money's sign.

* **An unknown currency raises** — `round/2` returns `{:error, …}`, which `split_with_rounding/3` passes to `mult!/2`. The `@spec` says `{Money.t(), Money.t()}`. Fixed for 6.5.0: the error from `round/2` is returned, and the `@spec` names it.

* **A long amount's remainder takes the other sign** — `split_with_rounding/3` rounded the quotient `Money.Arithmetic.div/2` had already rounded to 34 digits, so for an amount of 33 or more digits just below a multiple of the parts the share crossed the unit boundary and the `:down` retry, rounding the same quotient, could not recover: USD 140.01999999999999999999999999999999 in 7001 parts left -1E-32, and 268 of 336 constructed amounts of 34 to 42 digits failed S3. An exponent above 6144 or below -6176 raised from `div!/2`. Found while stating S3 (2026-12-15) and fixed for 6.5.0: `Money.Rounding.split_decimal/5` rounds the exact quotient with `round_quotient/5` and computes the remainder with integers; the share is unchanged on 1,910,160 ordinary cases.

* **The rounding mode never changes a split** — the proof of S1 to S3 shows that a remainder of the money's sign below `n` units leaves one share only, the quotient truncated to whole units: a mode that rounds away from zero leaves a remainder of the other sign, and the `:down` retry undoes it. So `:rounding_mode` has no effect on `split/3` for a finite amount, though the doc described it as rounding with the mode. Found while proving S3 (2026-12-16). Decided (Kip, 2026-12-16): document the truncation. `split_decimal/4` takes no mode and truncates with `:down` once; `split/3` still checks `:rounding_mode`, and its doc says the share is always truncated. S1 to S4 are restated without the mode.

### `Money.spread/3`

* **A share's rounding error raises** — `spread/3` piped `round/2` for each share into `sub!/2`, so an invalid `:rounding_mode`, `:currency_digits` or options list raised `Money.Invalid`, and a trap in the caller's context raised from `mult!/2`, `add!/2` or `Decimal.div/2`. Fixed for 6.5.0: every share's rounding and arithmetic error is returned as `{:error, …}`.

* **Portions are not validated** — 0, a negative count or `[]` raise `RuntimeError` ("Amount to spread must be Money.t()") or `FunctionClauseError`; portions summing to zero (`[0, 0]`, `[1, -1]`) and non-numeric portions raise `ArithmeticError`; a number after a money raises; an amount that is not a money raises `RuntimeError`; and `spread([], …)` returns `[]`. Fixed for 6.5.0 (Kip, 2026-12-15): each returns `{:error, …}`; negative portions that do not sum to zero are still accepted, and `spread([], …)` still returns `[]`, as its test documents.

* **Cash shares do not add up, and wide amounts spread unevenly** — `spread/3` rounded the amount to the currency's digits but each share with the caller's options, so with `currency_digits: :cash` the last share was rounded again and the shares missed the total (`:DKK` 1.01 in two cash halves gave 0.50 + 0.50). Integer and float portions went through float division in `prop_remaining/2`, so USD 1E40 in thirds gave shares 1E24 apart, and monies through a 34-digit quotient. Fixed for 6.5.0 (2026-12-16): `Money.Rounding.spread_decimal/5` rounds the amount with the options and computes every share with integers, exactly; floats are read as their shortest decimals. A digital token's shares are quotients to 34 digits.

* **`to_integer_exp/2` loses digits beyond 34** — `Money.to_integer_exp(USD 100000465116279069767441860465116.28)` returned the coefficient `…630` and a remainder of -0.02, and followed the caller's context. Found while testing the `spread/3` fix and fixed, 2026-12-16.

### Arithmetic

* **Money arithmetic follows the caller's Decimal context** — `add/2`, `mult/2` and `div/2` read `Decimal.Context` (and `round/2` did before 6.5.0) from the process dictionary. Under `Decimal.Context.update(&%{&1 | precision: 5})`, `Money.add(USD 1234.56, USD 0.01)` returns USD 1234.6 without any error, and `Money.round(USD 1234.567)` raised before 6.5.0, which rounds without the context. With the default context (precision 34), two 38-digit amounts add to a rounded 34-digit result. Decided and fixed for 6.5.0 (Kip, 2026-12-15): `Money.Arithmetic` adds, subtracts and multiplies finite amounts exactly with integers and divides to 34 digits with banker's rounding, whatever the caller's context; an exponent outside -6176 to 6144 is an error, not an Infinity money. `Money.to_currency/3` multiplies by the target rate and divides by the source rate, so a conversion rounds once.

* **Dividing by zero raises** — `Money.div(money, 0)` raises `Decimal.Error`; its `@spec` promises `{:ok, …}` or `{:error, …}`. Fixed for 6.5.0: a zero divisor, a value that is not a money, an amount that is not a `Decimal`, and a division Decimal refuses (±Infinity by ±Infinity) or the caller's context traps return `{:error, …}`. The division no longer follows the caller's context (below).

* **Adding, subtracting and multiplying raise** — `add/2`, `sub/2` and `mult/2` raise `FunctionClauseError` for a value that is not a money or an amount that is not a `Decimal`, and `Decimal.Error` for ±Infinity less ±Infinity, ±Infinity by zero and any signal the caller's context traps; their `@spec`s promise `{:ok, …}` or `{:error, …}`. Found 2026-12-15 and fixed for 6.5.0: each returns `{:error, …}`, through the same Decimal boundary as `div/2`. Overflow is now an error rather than an Infinity money.

### `Money.put_fraction/2`

* **The integer part is rounded, not kept** — USD 2.51 with 99 gives 3.99, and USD -2.49 with 99 gives -1.01.

* **It assumes two fraction digits** — the arithmetic is `(100 - upto) * 10^-digits`, so JPY refuses every fraction, KWD (three digits) with 50 gives 2.95 rather than 2.050, and KWD refuses 999.

* **100 is accepted for a two-digit currency** — USD 2.49 with 100 gives 3.0.

* **It goes through floats** — `Decimal.from_float/1` of `:math.pow/2`, which a law cannot follow.

All four fixed for 6.5.0 (Kip, 2026-12-15): `put_fraction/2` keeps the truncated integer part and the sign, sets a fraction from 0 to `10^d - 1` with the currency's `d` digits in integers, and returns `{:error, …}` for any other fraction, an infinite amount, an exponent above 6144 and a value that is not a money. USD 1.99 with the default 0 is now 1.00 where it was 2.0.

### Dependencies

* **Decimal 3.2.0 in `mix.lock` has an advisory** — `mix deps.get` reports EEF-CVE-2026-137152 (CPU exhaustion in `Decimal.parse/1` on a long run of fraction zeros). Decimal 3.2.1 was published 2026-12-11; the lock moved to it on this branch.

## Pick 1: `Money.round/2`

### Code

`Money.round/2`, `round_money/2`, `round_amount/4`, `scaled_fraction/3`, `increments_away/5`, `tie_away/2`, `increment_from_options/2`, `rounding_mode_from_options/1` and `digits_from_options/2` in `lib/money.ex`. Since 6.5.0 they use integers alone, with `Decimal.new/3` to build the result.

### Properties

Write `R(m, c, o)` for the rounded amount of a money `m` in currency `c` under options `o`, `d` for the digits `o` selects, and `u` for the unit: the increment times 10^-d, or 10^-d when the increment is 0 or `nil`.

* **R1, totality** — for every finite `Decimal` amount, every currency meeting the invariant, every `:currency_digits` (`:iso`, `:cash`, `:accounting`, or an integer from 0 to a stated bound) and every Decimal rounding mode, `R` returns a money and never raises. An invalid option returns `{:error, …}`. This is the law that would have caught the HUF crash fixed in 6.4.0, and it holds since 6.5.0 for `:currency_digits` up to 6143 and exponents up to 6144.

* **R2, digits kept** — the result's exponent is exactly `-d` (DKK cash 123.50 is "123.50", the 6.4.0 decision), and its currency is the input's.

* **R3, the chosen neighbour** — the result is a multiple of `u`, and it is the lower or the upper neighbouring multiple of the amount itself as the mode chooses, with ties decided on the amount. This failed for even increments before 6.5.0 (above).

* **R4, idempotence** — `R(R(m, c, o), c, o) = R(m, c, o)`.

* **R5, monotonicity** — for the nearest modes and the directed modes, `a ≤ b` implies `R(a) ≤ R(b)`. A price list that is ordered stays ordered.

* **R6, digital tokens** — a token's amount is returned unchanged.

### Cost and code changes

* **A pure core that takes the currency** — `Money.round/2` reads the currency with `Money.Currency.currency_for_code/1`, which a law cannot reach (see "Limits"). Move the rounding into public `@doc false` functions that take the `%Localize.Currency{}` struct, for example `Money.Rounding.round(amount, currency, options)`, and keep `Money.round/2` as the lookup followed by that call. The core returns its errors as data (`{:error, {:invalid_digits, value}}`) and the wrapper builds the message, because a message built with `inspect/1` must be cut off and an error branch that reaches it cannot be proven.

* **Round once to the increment** — done for 6.5.0: the private `round_amount/4` divides the coefficient by the increment with integers and lets `Decimal.round/3` choose the neighbour from a two-place stand-in for the quotient (sign, parity, fraction against one half), so the division is exact and needs no Decimal context. A law over it is integer division and `omega`, as Localize's `increment_chooses_multiple/6` for `Localize.Utils.Decimal.round_to_increment/3` (committed `37fb0147` on Localize's `formal-verification` branch, in no released Localize) shows. Decided (Kip, 2026-12-16): Money keeps its own implementation and proofs. Localize's `round_to_increment/3` is on its `main` but in no release up to 1.14.3, would need a Localize floor above `~> 1.5`, and does not cover what Money's core shares with `split/3`, `spread/3` and `to_integer_exp/2` (errors as data, amounts wider than 34 digits).

* **Invariant predicate and data test** — `Money.Rounding.currency_shaped?/1` (digits, cash digits and ISO digits are non-negative integers or `nil` where CLDR allows it, increments are non-negative integers or `nil`), with an ExUnit test that runs it over `Localize.Currency.known_currency_codes/0` and over currencies built with `Money.Currency.new/2`.

## Pick 2: `Money.split/3`

### Code

`Money.split/3` and `split_with_rounding/3` in `lib/money.ex`, which call `div!/2`, `round/2`, `mult!/2`, `sub!/2` and `compare/2`.

### Properties

Write `{s, r} = split(m, n, o)` and `u` as in pick 1.

* **S1, conservation** — `n × s + r = m` exactly, for every finite amount whose `n`-fold products fit Decimal's precision and every `n ≥ 1`. Nothing is created or lost.

* **S2, the share is rounded** — `s` is a multiple of `u` with exponent `-d`, as `R` gives.

* **S3, the remainder is bounded** — for `m ≥ 0`, `0 ≤ r < n × u`. Note that the bound is `n` units, not one: USD 200 in 3 parts leaves 0.02. For `m < 0` the mirrored bound `-n × u < r ≤ 0` is what conservation suggests, and it holds since 6.5.0.

* **S4, totality** — for `n ≥ 1` and every currency meeting the invariant, `split/3` returns a pair; `n = 0` and an unknown currency return `{:error, …}` rather than raise. Both hold since 6.5.0, up to the Decimal limits under R1.

* **S5, spread** — `spread/3` gives as many shares as portions, each a multiple of `u`, summing exactly to the rounded amount. Since 6.5.0 every kind of portions is read as decimals and spread with integers by `Money.Rounding.spread_decimal/5`, so the law covers them all.

* **S6, spread keeps signs** — each share of `spread/3` is zero or has the sign of its portion (for an amount and a sum of portions of the same sign, and the opposite sign otherwise), so a zero portion has a zero share. This failed for `:half_up` and `:up` before 6.6.0 (issue 216), which S5 did not catch because it says nothing about a share's sign.

### Cost and code changes

* **The same core** — `Money.Rounding.split(amount, currency, parts, options)` over the pure rounding of pick 1, with `Money.split/3` as the wrapper. S1 to S3 then follow from R2 and R3 and integer arithmetic on the coefficients.

* **The negative case is decided** — a negative money's remainder takes its sign (the share is rounded towards zero, `:down`, when the mode leaves one of the other sign), and `split/3` returns `{:error, …}` for parts that are not a positive integer (Kip, 2026-12-15). An exhaustive test in `test/split_test.exs` checks S1 to S3 over amounts of both signs, 1 to 12 parts, every rounding mode and six currencies.

## Later candidates

* **`to_integer_exp/2` and `from_integer/3`** — E1: `integer × 10^exponent + remainder = money` exactly. E2: `to_integer_exp(from_integer(i, c, o), o) = {code, i, -d, zero}` when `i × 10^-d` is a multiple of `u`. Proven 2026-12-16 over `Money.Rounding.integer_exp_decimal/4`, which `Money.to_integer_exp/2` now calls.

* **Arithmetic** — over `Money.Arithmetic`, which reads no process state. A1: `add/2`, `sub/2` and `mult/2` are exact (the result's value is the exact sum, difference or product of the operands' values); A2: two currencies always give `{:error, …}`; A3: `div/2`'s quotient is within half a unit in its 34th digit of the exact quotient.

* **`put_fraction/2`** — rewritten for 6.5.0 in integer arithmetic (keep the integer part, set exactly `d` fraction digits, refuse `upto ≥ 10^d`), so P1 is now provable: the result's integer part is the amount's truncated integer part and its fraction is `upto × 10^-d`. Proven 2026-12-16.

## Limits that bite Money

* **Currency data is out of reach** — `Money.Currency.currency_for_code/1` calls `Localize.Currency.currency_for_code/2`, which reads the locale from the process dictionary, validates it, and reads locale data that Localize loads from ETF files into `:persistent_term` (and may download at runtime); custom currencies come from `Money.Currency.Store`, a GenServer over `:persistent_term`. Lynx cannot read files, and its `:persistent_term` starts empty, so a law that calls `Money.round/2` as written can never return. This is why both picks pass the currency struct in. Cutting `currency_for_code/1` off does not help: every path through `round/2` reaches it.

* **Elixir floor** — Lynx needs Elixir 1.18 or later and ex_money's floor is `~> 1.17`. Lynx is therefore declared only in the `:laws` environment, so `mix test` and the 1.17 matrix rows never fetch it, and the laws run on the lint toolchain alone.

* **Decimal's context is process state** — Decimal reads its context with `Process.get/2` and records flags with `Process.put/2`, so any law reaching `Decimal.add/2`, `mult/2`, `div/2` or `round/3` is `sequential` and holds for the default context (precision 34, `:half_up`, exponents from -6143 to 6144) only. Integer cores avoid this: rounding in `round_amount/4` and arithmetic in `Money.Arithmetic` read no process state.

* **Decimal's own size** — Decimal 3.2's bounded addition and quantize checks (the CVE-2026-32686 work) are on the paths a law reaches. Lynx's Decimal example cuts off `pow10/1`, `strip_trailing_zeros/2` and `integer_decimal_digit_count/1` and proves only `new`, `compare` and `to_integer`. Laws that reach `Decimal.round/3` will be expensive; another reason to round with integers.

* **Exported functions only, no module cycles** — a law reaches only public functions, so the core is public with `@doc false`. `Money.Currency` does not call `Money`, so the core has no cycle, as long as it calls neither `Money.Currency` nor Localize's locale functions.

* **Built-ins** — `:lists.keyfind/3` is modelled, so `Keyword.get/3` translates. Floats are opaque (`:math.pow/2` is modelled, but `Decimal.from_float/1` formats through `:io_lib_format`), so `put_fraction/2` as written, `mult/2` and `div/2` by a float, and `Money.Financial` stay out. `inspect/1` in error messages must be cut off.

* **Proofs follow the compiled code** — an Elixir, OTP, Decimal or Localize upgrade can break a proof whose law still holds. A lock update that moves Decimal means re-running the laws, and occasionally re-proving.

## Infrastructure

The spike set this up on this branch, following Localize:

* **The `:laws` environment** — `{:lynx, "~> 0.3", only: :laws}` declared by `maybe_lynx/0` only when `Mix.env()` is `:laws`, `test_paths(:laws)` naming `laws/`, `config/laws.exs` (no exchange rate service), `laws/test_helper.exs`, a root `lean-toolchain` (`leanprover/lean4:v4.36.0`), Lynx's macros in `.formatter.exs`, and `/tmp/` in `.gitignore` for the Lean files `LYNX_DEBUG` writes. `mix.lock` gains the `lynx` entry.

* **The first law** — `integer_compare/3` in `laws/money_laws_test.exs`: for every atom currency and every pair of integers, `Money.compare/2` of the two monies is the integers' order. It builds the monies as structs, cuts off Decimal's coercion and error paths and `inspect/1`, and proves a reduction lemma from `Money.compare/2` to `Decimal.compare/2` before Lynx's own Decimal case analysis. `MIX_ENV=laws mix test` proves it in about 15 seconds uncached. Since `Money.compare/2` goes through `Money.Arithmetic.compare_money/2` (C1 and C2), the proof follows that path instead, with `String.Chars.to_string/1` and `Exception.message/1` cut off.

* **The `laws` CI job** — in `.github/workflows/ci.yml`, on the lint toolchain (Elixir 1.20.5 on OTP 29.2) only, installing Elan with `leanprover/lean-action` from `lean-toolchain`, caching `deps` and `_build` under a key that names the Lean toolchain as well as Elixir and OTP, and running `MIX_ENV=laws mix test`.

## Tasks

### Done

* [x] **Prove Z1 to Z5 for proration** — over `Money.Proration`, the core of `Money.Subscription`'s credits. `credit_prorates/8` (Z1): the credit is the price times the days remaining over the plan's days, rounded once to the neighbour the mode chooses; `credit_within_price/7` (Z2): for a price that is not negative and none to all of the days remaining, the credit is not negative and at most the price rounded in the same mode; `credit_days_same_plan/6` (Z3): the same price and days give back exactly the days remaining, in every mode; `credit_days_free_plan/6`, `credit_refuses_invalid_arguments/6` and `credit_days_refuses_invalid_arguments/6` (Z4): a free plan gives `{:error, :zero_price}` for a value and no days for none, and arguments outside their ranges, whatever terms they are, give `{:error, :invalid_arguments}`; and `credit_days_prorates/6` (Z5, added so that every valid argument is covered): the days are the exact quotient of the value by the new daily price, rounded once, for prices at any two exponents. The laws are about `Money.Proration`, not about the dates or the options `Money.Subscription` passes to it. 2026-12-22.

* [x] **Prove X1 and X2 for conversion** — `Money.to_currency/3` and `cross_rate/3` check each rate where they look it up and convert through `Money.Arithmetic.convert/3` and `cross_rate/2`. `arithmetic_convert_divides/3` (X1): with positive finite rates, the conversion is `div/2` of the exact product of the amount and the target rate by the source rate, so A3 bounds it within half a unit in the 34th digit, and the cross rate likewise; `arithmetic_convert_refuses_rates/3` (X2): any rate that is not a positive finite decimal gives `{:error, :invalid_rate}`, whatever the amount. 2026-12-16.

* [x] **Make every public `Money` function total or a strict predicate** — a sweep calling each public function from a valid call with one argument replaced by nine bad values found 23 that raised `FunctionClauseError` or `BadMapError`. Predicates now raise `ArgumentError` naming the value (Kip, 2026-12-16: predicates raise unless they are type predicates); the rest return `{:error, {exception, message}}`. 2026-12-16, branch `formal-verification`.

* [x] **Prove N1 to N4 for `negate/1` and `abs/1`** — `Money.negate/1`, `negate!/1` and `abs/1` go through `Money.Arithmetic.negate_money/1` and `abs_money/1`, which flip or clear the amount's sign without Decimal, so wide amounts keep their digits and the caller's context plays no part; a zero is positive and a NaN kept, as before. Laws `negate_money_negates/5` (N1), `negate_money_twice/5` (N2), `abs_money_absolute/5` (N3) and `negate_and_abs_refuse_non_money/1` (N4). 2026-12-16, branch `formal-verification`.

* [x] **Settle the rounding mode of `split/3` and Localize's rounding** — `split/3` documents its truncated share and `split_decimal/4` takes no mode, with S1 to S4 restated; Money keeps its own rounding core rather than Localize's `round_to_increment/3`. 2026-12-16, Kip.

* [x] **Choose the first picks** — `round/2` and `split/3`, then every candidate in the table; all are proven. 2026-12-15, Kip.

* [x] **Prove M1 and M2 for `sum/2`** — `Money.sum/2` adds monies of one currency through `Money.Arithmetic.sum_money/1`, a fold of `add_money/2` that stops at the first error; an empty list, a value that is not a money and an add error part-way return errors where they raised. Laws `sum_money_exact/2` (a non-empty list of monies of one currency with finite amounts in range sums exactly, at the lowest exponent, with the last money's format options) and `sum_money_refuses_currencies/6` (a money of another currency after them is always refused, whatever follows), with `rounding_lemmas/SumLemmas.lean`. 2026-12-16, branch `formal-verification`.

* [x] **Prove C1 and C2 for comparisons** — `Money.compare/2`, `cmp/2`, `min/2`, `max/2` and `clamp/3` now go through `Money.Arithmetic.compare_money/2`, which compares exactly with integers and returns errors as data; NaN and non-money arguments return errors where they raised. Laws `comparison_refuses_currencies/6` (two currencies always give `{:error, {:different_currencies, left, right}}`) and `comparison_orders/5` (finite amounts in range of one currency are ordered as their exact values, whatever their format options). The spike law `integer_compare/3` is re-proven over the new path. 2026-12-16, branch `formal-verification`.

* [x] **Prove A2 for `Money.Arithmetic`** — `Money.add/2` and `Money.sub/2` now call `Money.Arithmetic.add_money/2` and `sub_money/2`, which check the currencies and return errors as data, so the messages built with `inspect/1` stay out of the law. Law `arithmetic_refuses_currencies/6`: two monies whose currencies differ (`!=`) give `{:error, {:different_currencies, left, right}}` from both, whatever their amounts and format options. 2026-12-16, branch `formal-verification`.

* [x] **Prove valid options succeed** — `rounding_terms_succeeds/3`: on a currency for which `currency_shaped?/1` holds, any valid `:currency_digits` choice and rounding mode give rounding terms, never an error; with `rounding_terms_total/2` and the data test over CLDR, R1 covers the options. 2026-12-16, branch `formal-verification`.

* [x] **Resolve options in the core and prove R1 over them** — `Money.Rounding.rounding_terms/2` chooses the digits, increment and mode from a `%Localize.Currency{}` and the options, errors as data, for `round/2`, `split/3`, `spread/3` and `to_integer_exp/2`; `currency_shaped?/1` holds for every CLDR currency (data test). Law `rounding_terms_total/2`: for any currency and options term, usable terms or an error, never an exception (`OptionLemmas.lean`). 2026-12-16, branch `formal-verification`.

* [x] **Prove R1 for invalid amounts** — `round_decimal_refuses_invalid_amounts/4`: an amount that is not a finite decimal, whatever term it is and whatever the other arguments, gives NaN back unchanged or an error. With `round_decimal_shaped/6`, `round_decimal_refuses_large_exponents/6` and `round_decimal_refuses_invalid_arguments/6`, `round_decimal/4` never raises. 2026-12-16, branch `formal-verification`.

* [x] **Prove R1 for invalid arguments** — `round_decimal_refuses_invalid_arguments/6`: a finite amount with exponent at most 6144 and digits, an increment or a mode outside their ranges, whatever terms they are, gives `{:error, :invalid_arguments}`. 2026-12-16, branch `formal-verification`.

* [x] **Prove A3 for `Money.Arithmetic`** — `arithmetic_div_half_unit/2`: for finite operands with exponents from -6176 to 6144 and a non-zero divisor, `div/2` returns a quotient of at most 34 digits with the product of the signs, whose distance from the exact quotient times the divisor is at most half a unit in its last digit, or `{:error, :exponent_out_of_range}`. `digit_count/1` now counts with `Integer.digits/1`. 2026-12-16, branch `formal-verification`.

* [x] **Prove A1 for `Money.Arithmetic`** — `arithmetic_add_exact/2`, `arithmetic_sub_exact/2` and `arithmetic_mult_exact/2`: for finite operands with exponents from -6176 to 6144, the sum and difference are exact at the smaller exponent and the product is exact at the sum of the exponents (when that is in range). 2026-12-16, branch `formal-verification`.

* [x] **Prove P1 for `put_fraction/2`** — `put_fraction_decimal_keeps_whole/5` over the new `Money.Rounding.put_fraction_decimal/3`: the result keeps the sign, has exponent `-d`, its remainder by `10^d` is the fraction and its quotient is the largest whole number no greater than the amount's magnitude. `Money.put_fraction/2` scales an exponent below -6176 to -6176 first (exact), so the core only sees exponents in range. 2026-12-16, branch `formal-verification`.

* [x] **Prove E1 and E2** — `integer_exp_decimal_reconstructs/6` (the integer in units of `10^-d` and the remainder add up to the amount exactly) and `integer_exp_decimal_round_trips/4` (a multiple of the increment, built as `from_integer/3` builds it, comes back unchanged with a zero remainder), with `Money.Arithmetic.sub/2` proven exact for finite operands in range. 2026-12-16, branch `formal-verification`.

* [x] **Fix `to_integer_exp/2` beyond 34 digits** — the integer comes from the rounded amount with integer arithmetic and `Money.normalize/1` strips zeros exactly through `Money.Arithmetic.normalize/1`, so neither loses digits nor follows the caller's context; NaN and non-money return errors. 2026-12-16, branch `formal-verification`.

* [x] **Prove S6 over `spread_decimal/5`** — `spread_decimal_follows_portions/7`, for the same amounts and portions as S5, negative portions included, and every mode. `share_near` in `SpreadingLemmas.lean` is the invariant: what remains is always within one unit of what is owed. Fixed and proven together, with `share_towards/2` in `Money.Rounding`. 2026-12-24, for 6.6.0.

* [x] **Prove S5's errors** — `spread_decimal_refuses_zero_sums/7` (`{:error, :zero_portions}` for valid portions whose exact sum is zero), `spread_decimal_refuses_no_portions/6` (`{:error, :invalid_arguments}` for `[]`) and `spread_decimal_refuses_exponents/11` (`{:error, :exponent_out_of_range}` for valid portions, then a finite decimal with an exponent outside -6176 to 6144, then any portions). 2026-12-16, branch `formal-verification`.

* [x] **Prove S5 over `spread_decimal/5`** — `spread_decimal_spreads/7` in `laws/money/rounding_laws_test.exs` with `rounding_lemmas/SpreadingLemmas.lean`: for every finite amount with exponent up to 6144, every non-empty list of finite decimal portions with exponents -6176 to 6144 whose exact sum is not zero, and valid digits, increment and mode, the result is `{:ok, shares}` with one share for each portion, each a non-negative multiple of the increment at `-digits` with a sign of one, adding up exactly to `round_decimal/4`'s result. 2026-12-16, branch `formal-verification`.

* [x] **Spread exactly in `spread/3`** — `Money.Rounding.spread_decimal/5` rounds the amount with the options and computes the shares with integers, so cash shares add up and wide amounts and number portions spread evenly. 2026-12-16, branch `formal-verification`, for 6.5.0.

* [x] **Prove S1 to S4 over `split_decimal/5`** — in `laws/money/rounding_laws_test.exs` with `rounding_lemmas/SplittingLemmas.lean`: `split_decimal_conserves/7` (S1), `split_decimal_shaped/7` (S2) and `split_decimal_bounded/7` (S3) for every finite amount with exponent -6176 to 6144, parts, digits, increment and mode, which also gives S4's `{:ok, {share, remainder}}`; `split_decimal_refuses_exponents/7` and `split_decimal_refuses_parts/7` the S4 errors. `split_decimal_eval` shows the share is always the truncated quotient. 2026-12-16, branch `formal-verification`; restated the same day over `split_decimal/4`, which takes no mode (laws of arity 6).

* [x] **Prove R6 over `Money.round/2`** — `round_returns_tokens/3` in `laws/money_laws_test.exs`: a money whose currency is a nine-byte binary (a digital token) comes back unchanged, whatever its amount and options. 2026-12-15, branch `formal-verification`.

* [x] **Prove R4 and R5 over `round_decimal/4`** — `round_decimal_idempotent/6`: a rounded amount rounds to itself. `round_decimal_monotone/9`: for two amounts at any exponents, compared at the lower one, the first rounds to at most the second, in every mode; `rounded_rescaled` shows rounding depends only on the amount's value (1.5 and 1.50 round alike). 2026-12-15, branch `formal-verification`.

* [x] **Prove R3 over `round_decimal/4`** — `round_decimal_chooses_neighbour/6`: for every finite amount with exponent at most 6144, digits, increment and mode, the result is a whole number of units, equal to the amount when it is one and otherwise its lower or upper neighbour as the mode chooses, with ties broken on the amount. The specification uses the exact fraction, not the code's shortcut for tiny amounts, which `rounded_exact` shows agrees. 2026-12-15, branch `formal-verification`.

* [x] **Prove R2 and R1 over `round_decimal/4`** — `round_decimal_shaped/6`: every finite amount with exponent at most 6144 and valid arguments gives `{:ok, decimal}` with the amount's sign, exponent `-digits` and a non-negative multiple of the increment; `round_decimal_refuses_large_exponents/6`: a larger exponent gives `{:error, :exponent_out_of_range}`. In `laws/money/rounding_laws_test.exs`. 2026-12-15, branch `formal-verification`.

* [x] **Extract the pure rounding core** — `Money.Rounding.round_decimal/4` rounds a decimal to digits, an increment and a mode with integers, returning `{:error, atom}`; `Money.round/2` resolves the currency and options and builds the messages. 2026-12-15, branch `formal-verification`.

* [x] **Decide Money's Decimal context** — `Money.Arithmetic` makes `add/2`, `sub/2` and `mult/2` exact and `div/2` 34 digits with banker's rounding, independent of the caller's context; exponents outside -6176 to 6144 are errors. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Validate `spread/3`'s portions** — a count below 1, an empty list, portions summing to zero, mixed or non-numeric portions, monies in more than one currency and an amount that is not a money return `{:error, …}`. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Return `spread/3`'s rounding and arithmetic errors** — an invalid option for `round/2` or a trap in the caller's context returns `{:error, …}` for every kind of portions. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Fix the `add/2`, `sub/2` and `mult/2` totality defects** — a value that is not a money, a non-`Decimal` amount and an operation Decimal refuses or traps return `{:error, …}`. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Rewrite `put_fraction/2`** — integer arithmetic for any number of digits, the integer part and sign kept, errors for an invalid fraction or amount. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Fix the `div/2` totality defect** — a zero divisor, a value that is not a money, a non-`Decimal` amount and a division Decimal refuses or traps return `{:error, …}`. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Fix the `round/2` totality defects** — invalid options, out-of-range digits and exponents, infinite amounts and values that are not a money return `{:error, …}`; rounding uses integers alone. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Fix the `split/3` long-amount defect** — `split/3` rounds the exact quotient through `Money.Rounding.split_decimal/5`, so an amount of 33 or more digits keeps a remainder of its sign, and an exponent outside -6176 to 6144 returns an error where it raised. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Fix the `split/3` defects** — the remainder takes the money's sign, and parts that are not a positive integer, an unknown currency or an invalid option return `{:error, …}`; checked exhaustively in `test/split_test.exs`. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Fix the cash rounding double rounding** — Kip chose the nearest multiple to the amount as given, so R3 is a law; `Money.round/2` rounds once with integer arithmetic, checked exhaustively against an exact reference in `test/money_test.exs` and `test/custom_currency_test.exs`. 2026-12-15, branch `formal-verification`, for 6.5.0.

* [x] **Add the `laws` CI job** — on the lint toolchain, Elan from `lean-toolchain` through `leanprover/lean-action`, `deps` and `_build` cached under a key naming Lean, Elixir and OTP. 2026-12-15, branch `formal-verification`.

* [x] **Update Decimal to 3.2.1** — clears EEF-CVE-2026-137152 from the lock; the full suite and the `compare` law pass against it. 2026-12-15, branch `formal-verification`.

* [x] **Set up the laws environment and prove the first law** — Lynx `only: :laws`, `laws/`, `lean-toolchain`, `config/laws.exs`, formatter macros, and `integer_compare/3` for `Money.compare/2` proven. 2026-12-15, branch `formal-verification`.
