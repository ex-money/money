# TODO

Functional work on ex_money. Designs live in `plans/`; what shipped is in the CHANGELOG.

## Blocked

* [ ] **Merge PR #213** — historic rates for a `DateTime` through an optional `historic_rates_period/2` callback, then its CHANGELOG entry, for the release after 6.6.0. Blocked on the author's changes: a separate store for period rates, validation of the `DateTime`, periods computed in the caller with a maximum, and `{:error, reason}` in the callback's spec.

## Deferred

* [ ] **Tax labels and display helpers** — to be a separate library, `money_tax`, since its data and release cadence are its own. Revive by creating its repository and moving [plans/money_tax.md](plans/money_tax.md) there.

* [ ] **Prove `Money.Financial`** — it computes with floats and `:math.pow/2`, which Lynx treats as opaque. Revive if it moves to decimal arithmetic.

## Done

* [x] **Keep the sign of a portion in `Money.spread/3`** — `:half_up` and `:up` gave a zero portion a share, and `:up` a portion a share of the opposite sign (issue 216). Proven as law S6. 2026-12-24, for v6.6.0.

* [x] **Round with Localize** — `Money.round/2` uses `Localize.Currency.round/3`, and rounding, splitting and spreading default to the digits money is formatted with. 2026-12-24, for v6.6.0.

* [x] **Format money ranges** — `Money.to_range_string/3`, with the currency written once where the locale puts it. Design in [plans/money_range.md](plans/money_range.md). 2026-12-22, for v6.6.0.

* [x] **Accept `Decimal` portions in `Money.spread/3`** — alone or mixed with integers and floats. 2026-12-22, for v6.6.0.

* [x] **Validate `:round_nearest` in `Money.Currency.new/2`** — it, `:cash_round_nearest`, `:digits` and `:cash_digits` are checked when the currency is defined, and the documentation says what an increment counts. 2026-12-22, for v6.6.0.

* [x] **Refuse an effective date outside the current interval** — `Money.Subscription.change_plan/3` returns a `DateError`; the day the next interval starts is accepted, as `:next_period`. 2026-12-22, for v6.6.0.

* [x] **Return errors from `Money.Subscription.new/3` for bad arguments** — a plan without a finite price, a date that does not exist and options that are not a keyword list return an error. 2026-12-22, for v6.6.0.

* [x] **Return errors from `Money.Subscription.change_plan/3` for bad arguments** — plans in different currencies and invalid plans, subscriptions, dates and options return an error. 2026-12-22, for v6.6.0.

* [x] **Recognise the extended interval after `prorate: :period`** — it is one interval, and a second change within it credits the price and the credit that extended it. 2026-12-22, for v6.6.0.

* [x] **Refuse a plan interval of no days** — a plan's count of intervals is a positive integer wherever a plan is given, so no subscription function loops for ever. 2026-12-22, for v6.6.0.

* [x] **Keep the billing day in subscription intervals** — monthly and yearly plans keep the day of their first interval, through short months, leap years and plan changes. 2026-12-22, for v6.6.0.

* [x] **Prove subscription proration** — laws Z1 to Z5 over `Money.Proration` in [plans/formal-verification.md](plans/formal-verification.md). 2026-12-22, for v6.6.0.

* [x] **Round subscription credits once** — credits and credit days come from exact values through `Money.Proration`, over the days of the current interval. 2026-12-22, for v6.6.0.

* [x] **Release exact arithmetic and total functions** — `Money.Arithmetic` and `Money.Rounding` cores, errors instead of exceptions, and Lynx proofs of every candidate in [plans/formal-verification.md](plans/formal-verification.md). 2026-12-16, v6.5.0.

* [x] **Money form input** — `<.money_input>` and `<.currency_picker>`, published as the separate package [`ex_money_input`](https://hex.pm/packages/ex_money_input), whose own `TODO.md` tracks what is left. Design in [plans/money_input.md](plans/money_input.md). 2026-05-15, `ex_money_input` v0.1.0.
