# TODO

Functional work on ex_money. Designs live in `plans/`; what shipped is in the CHANGELOG.

## Open

* [ ] **Recognise the extended interval after `prorate: :period`** — `Money.Subscription.current_interval_start_date/2` ignores the days of credit in the change, so a plan from January 15th extended to March 4th is said to start an interval on February 15th. It needs a decision on what a second change within that interval credits.

* [ ] **Decide what an effective date outside the current interval means** — `Money.Subscription.change_plan/3` accepts one, giving a negative credit after the interval's end and a credit above the price before its start.

* [ ] **Return errors from `Money.Subscription.change_plan/3` for bad arguments** — plans in different currencies and an unknown `:prorate` raise `FunctionClauseError`.

* [ ] **Validate `:round_nearest` in `Money.Currency.new/2`** — the doc gives "such as 0.05", which raises; the option is not checked when the currency is defined.

* [ ] **Review PR #213** — historic rates for a `DateTime` through an optional `historic_rates_period/2` callback. Two retriever crashes (a callback returning the wrong shape, a `DateTime` near year 9999), a breaking change for date-only services and no CHANGELOG entry remain.

* [ ] **Accept `Decimal` portions in `Money.spread/3`** — portions may be integers, floats or monies; a list of decimals returns an error, as it raised in 6.4.0.

* [ ] **Format money ranges** — `Money.to_range_string/3`. Design in [plans/money_range.md](plans/money_range.md).

* [ ] **Money form input** — a localizable number and money input with a Phoenix LiveView component. Design in [plans/money_input.md](plans/money_input.md).

* [ ] **Tax labels and display helpers** — snapshot tax rates and their display. Design in [plans/money_tax.md](plans/money_tax.md).

## Deferred

* [ ] **Prove `Money.Financial`** — it computes with floats and `:math.pow/2`, which Lynx treats as opaque. Revive if it moves to decimal arithmetic.

## Done

* [x] **Refuse a plan interval of no days** — a plan's count of intervals is a positive integer wherever a plan is given, so no subscription function loops for ever. 2026-12-22, for v6.6.0.

* [x] **Keep the billing day in subscription intervals** — monthly and yearly plans keep the day of their first interval, through short months, leap years and plan changes. 2026-12-22, for v6.6.0.

* [x] **Prove subscription proration** — laws Z1 to Z5 over `Money.Proration` in [plans/formal-verification.md](plans/formal-verification.md). 2026-12-22, for v6.6.0.

* [x] **Round subscription credits once** — credits and credit days come from exact values through `Money.Proration`, over the days of the current interval. 2026-12-22, for v6.6.0.

* [x] **Release exact arithmetic and total functions** — `Money.Arithmetic` and `Money.Rounding` cores, errors instead of exceptions, and Lynx proofs of every candidate in [plans/formal-verification.md](plans/formal-verification.md). 2026-12-16, v6.5.0.
