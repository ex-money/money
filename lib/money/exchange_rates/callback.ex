defmodule Money.ExchangeRates.Callback do
  @moduledoc """
  Default exchange rates retrieval callback module.

  When exchange rates are successfully retrieved, the function
  `latest_rates_retrieved/2` or `historic_rates_retrieved/2` is
  called to perform any desired serialization or processing.
  """

  @doc """
  Invoked after the latest exchange rates have been successfully retrieved.
  Use this callback to perform any desired side effects such as persisting
  rates to a database.
  """
  @callback latest_rates_retrieved(%{}, DateTime.t()) :: :ok

  @doc """
  Invoked after historic exchange rates for a given date, or for the period
  starting at a given `DateTime`, have been successfully retrieved. Use this
  callback to perform any desired side effects such as persisting rates to
  a database.
  """
  @callback historic_rates_retrieved(%{}, Date.t() | DateTime.t()) :: :ok

  @doc """
  Invoked when the latest exchange rates are retrieved. This default
  implementation does nothing.

  ### Arguments

  * `rates` is the map of currency codes to `t:Decimal.t/0` rates that
    was retrieved.

  * `retrieved_at` is the `t:DateTime.t/0` of the retrieval.

  ### Returns

  * `:ok`.

  ### Example

      iex> Money.ExchangeRates.Callback.latest_rates_retrieved(%{USD: Decimal.new(1)}, ~U[2026-01-01 00:00:00Z])
      :ok

  """
  @spec latest_rates_retrieved(%{}, DateTime.t()) :: :ok
  def latest_rates_retrieved(_rates, _retrieved_at) do
    :ok
  end

  @doc """
  Invoked when historic exchange rates are retrieved. This default
  implementation does nothing.

  ### Arguments

  * `rates` is the map of currency codes to `t:Decimal.t/0` rates that
    was retrieved.

  * `date` is the `t:Date.t/0` the rates are for, or the `t:DateTime.t/0`
    that starts their period.

  ### Returns

  * `:ok`.

  ### Example

      iex> Money.ExchangeRates.Callback.historic_rates_retrieved(%{USD: Decimal.new(1)}, ~D[2026-01-01])
      :ok

  """
  @spec historic_rates_retrieved(%{}, Date.t() | DateTime.t()) :: :ok
  def historic_rates_retrieved(_rates, _date) do
    :ok
  end
end
