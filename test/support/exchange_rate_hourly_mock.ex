# A `Money.ExchangeRates` implementation with historic rates by the hour. It
# reports each request to the process in `retriever_options.test_pid`, and its
# USD rate is the hour, so the rates of different periods can be told apart.
defmodule Money.ExchangeRatesHourlyMock do
  @moduledoc false
  @behaviour Money.ExchangeRates

  @impl true
  def get_latest_rates(_config) do
    {:ok, %{AUD: Decimal.new("0.7"), EUR: Decimal.new("1.2"), USD: Decimal.new(1)}}
  end

  @impl true
  def historic_rates_period(datetime, _config) do
    start = %{datetime | minute: 0, second: 0, microsecond: {0, 0}}
    {start, DateTime.add(start, 1, :hour)}
  end

  @impl true
  def get_historic_rates(%DateTime{hour: hour} = datetime, config) do
    send(config.retriever_options.test_pid, {:get_historic_rates, datetime})
    {:ok, %{AUD: Decimal.new("0.5"), EUR: Decimal.new("1.1"), USD: Decimal.new(hour)}}
  end

  def get_historic_rates(%Date{} = date, config) do
    send(config.retriever_options.test_pid, {:get_historic_rates, date})
    {:ok, %{AUD: Decimal.new("0.5"), EUR: Decimal.new("1.1"), USD: Decimal.new("0.7")}}
  end
end
