import Config

# The `:laws` environment runs the Lynx laws in `laws/` (see
# plans/formal-verification.md). The laws call pure functions only, so no
# exchange rate service is started.
config :localize,
  default_locale: :en

config :ex_money,
  auto_start_exchange_rate_service: false,
  exchange_rates_retrieve_every: :never,
  log_failure: nil,
  log_info: nil
