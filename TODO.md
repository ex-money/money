# TODO

Functional work on ex_money. Designs live in `plans/`; what shipped is in the CHANGELOG.

## Open

* [ ] **Prove subscription proration** — laws over `Money.Proration`: the credit is the exact value rounded once, never negative nor more than the rounded price while the interval lasts, and a plan of the same price and length gives back the days left. Tasks in [plans/formal-verification.md](plans/formal-verification.md).

* [ ] **Keep the billing day in subscription intervals** — `Money.Subscription.current_interval_start_date/2` steps from interval to interval without the anchor day, so a monthly plan from January 31st is on the 28th from March on, and a yearly plan from February 29th gives the invalid date 2025-02-29, on which `plan_days/3` raises.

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

* [x] **Round subscription credits once** — credits and credit days come from exact values through `Money.Proration`, over the days of the current interval. 2026-12-22, for v6.5.1.

* [x] **Release exact arithmetic and total functions** — `Money.Arithmetic` and `Money.Rounding` cores, errors instead of exceptions, and Lynx proofs of every candidate in [plans/formal-verification.md](plans/formal-verification.md). 2026-12-16, v6.5.0.
