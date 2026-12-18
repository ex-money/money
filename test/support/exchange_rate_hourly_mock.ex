# A `Money.ExchangeRates` implementation with historic rates by the hour. It
# reports each request to the process in `retriever_options.test_pid`, and its
# USD rate is the hour, or 0 for a date, so the rates of different periods can
# be told apart.
defmodule Money.ExchangeRatesHourlyMock do
  @moduledoc false
  @behaviour Money.ExchangeRates

  @impl true
  defdelegate get_latest_rates(config), to: Money.ExchangeRatesMock

  @impl true
  def historic_rates_period(datetime, _config) do
    start = %{datetime | minute: 0, second: 0, microsecond: {0, 0}}
    {start, DateTime.add(start, 1, :hour)}
  end

  @impl true
  def get_historic_rates(date_or_start, config) do
    send(config.retriever_options.test_pid, {:get_historic_rates, date_or_start})
    usd = Decimal.new(Map.get(date_or_start, :hour, 0))
    {:ok, %{AUD: Decimal.new("0.5"), EUR: Decimal.new("1.1"), USD: usd}}
  end
end
