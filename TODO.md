# TODO

Functional work on ex_money. Designs live in `plans/`; what shipped is in the CHANGELOG.

## Open

* [ ] **Round subscription credits once** — `Money.Subscription` divides the price by the plan's days and then multiplies, rounding twice and following the caller's `Decimal.Context`, so $35 per 30 days with 3 days left credits $3.51 rather than $3.50. The credit days in `extend_period/4` have the same defect.

* [ ] **Validate `:round_nearest` in `Money.Currency.new/2`** — the doc gives "such as 0.05", which raises; the option is not checked when the currency is defined.

* [ ] **Review PR #213** — historic rates for a `DateTime` through an optional `historic_rates_period/2` callback. Two retriever crashes (a callback returning the wrong shape, a `DateTime` near year 9999), a breaking change for date-only services and no CHANGELOG entry remain.

* [ ] **Accept `Decimal` portions in `Money.spread/3`** — portions may be integers, floats or monies; a list of decimals returns an error, as it raised in 6.4.0.

* [ ] **Format money ranges** — `Money.to_range_string/3`. Design in [plans/money_range.md](plans/money_range.md).

* [ ] **Money form input** — a localizable number and money input with a Phoenix LiveView component. Design in [plans/money_input.md](plans/money_input.md).

* [ ] **Tax labels and display helpers** — snapshot tax rates and their display. Design in [plans/money_tax.md](plans/money_tax.md).

## Deferred

* [ ] **Prove `Money.Financial`** — it computes with floats and `:math.pow/2`, which Lynx treats as opaque. Revive if it moves to decimal arithmetic.

## Done

* [x] **Release exact arithmetic and total functions** — `Money.Arithmetic` and `Money.Rounding` cores, errors instead of exceptions, and Lynx proofs of every candidate in [plans/formal-verification.md](plans/formal-verification.md). 2026-12-16, v6.5.0.
