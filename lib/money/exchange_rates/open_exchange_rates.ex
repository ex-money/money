defmodule Money.ExchangeRates.OpenExchangeRates do
  @moduledoc """
  Implements the `Money.ExchangeRates` for the Open Exchange
  Rates service.

  ## Required configuration:

  The configuration key `:open_exchange_rates_app_id` should be
  set to your `app_id`. For example:

      config :ex_money,
        open_exchange_rates_app_id: "your_app_id"

  or configure it via environment variable:

      config :ex_money,
        open_exchange_rates_app_id: {:system, "OPEN_EXCHANGE_RATES_APP_ID"}

  It is also possible to configure an alternative base url for this
  service in case it changes in the future. For example:

      config :ex_money,
        open_exchange_rates_app_id: "your_app_id"
        open_exchange_rates_url: "https://openexchangerates.org/alternative_api"

  """

  alias Money.ExchangeRates.HTTP

  @behaviour Money.ExchangeRates

  @open_exchange_rate_url "https://openexchangerates.org/api"

  @doc """
  Updates the retriever configuration with what Open Exchange Rates
  needs. This function is invoked when the exchange rate service starts
  up, just after the ETS table `:exchange_rates` is created.

  ### Arguments

  * `default_config` is the configuration returned by
    `Money.ExchangeRates.default_config/0`.

  ### Returns

  * the configuration, with `:retriever_options` holding the service's
    URL and the `:open_exchange_rates_app_id` from the application
    environment.

  ### Example

      config = Money.ExchangeRates.OpenExchangeRates.init(Money.ExchangeRates.default_config())
      config.retriever_options.url
      #=> "https://openexchangerates.org/api"

  """
  @impl true
  def init(default_config) do
    url = Money.get_env(:open_exchange_rates_url, @open_exchange_rate_url)
    app_id = Money.get_env(:open_exchange_rates_app_id, nil)
    Map.put(default_config, :retriever_options, %{url: url, app_id: app_id})
  end

  @doc false
  @spec decode_rates(binary() | list()) :: map()
  def decode_rates(body) when is_list(body) do
    body
    |> List.to_string()
    |> decode_rates()
  end

  def decode_rates(body) when is_binary(body) do
    %{"base" => _base, "rates" => rates} = :json.decode(body)

    rates
    |> Localize.Utils.Map.atomize_keys()
    |> Enum.map(fn
      {k, v} when is_float(v) -> {k, Decimal.from_float(v)}
      {k, v} when is_integer(v) -> {k, Decimal.new(v)}
    end)
    |> Enum.into(%{})
  end

  @doc """
  Retrieves the latest exchange rates from the Open Exchange Rates site.

  Typically this function is called by the exchange rates retrieval
  service although it can be called outside that context as
  required.

  ### Arguments

  * `config` is the retrieval configuration. When invoked from the
    exchange rates service this will be the config returned from
    `Money.ExchangeRates.config/0`.

  ### Returns

  * `{:ok, rates}` if the rates can be retrieved, or

  * `{:ok, :not_modified}` if the rates are unchanged since the last
    retrieval, or

  * `{:error, reason}` if rates cannot be retrieved.

  ### Example

      Money.ExchangeRates.OpenExchangeRates.get_latest_rates(Money.ExchangeRates.config())
      #=> {:ok, %{AUD: Decimal.new("1.52"), EUR: Decimal.new("0.92"), USD: Decimal.new("1"), ...}}

  """
  @impl true
  def get_latest_rates(config) do
    url = config.retriever_options.url
    app_id = config.retriever_options.app_id
    retrieve_latest_rates(url, app_id, config)
  end

  defp retrieve_latest_rates(_url, nil, _config) do
    {:error, app_id_not_configured()}
  end

  @latest_rates "/latest.json"
  defp retrieve_latest_rates(url, app_id, config) do
    case HTTP.get(url <> @latest_rates <> "?app_id=" <> app_id, verify_peer: config.verify_peer) do
      {:ok, :not_modified} -> {:ok, :not_modified}
      {:ok, response} -> {:ok, decode_rates(response)}
      error -> error
    end
  end

  @doc """
  Retrieves the historic exchange rates for a date from the Open
  Exchange Rates site.

  Typically this function is called by the exchange rates retrieval
  service although it can be called outside that context as
  required.

  ### Arguments

  * `date` is a `t:Date.t/0` or any date-compatible map or struct
    (`t:Calendar.date/0`).

  * `config` is the retrieval configuration. When invoked from the
    exchange rates service this will be the config returned from
    `Money.ExchangeRates.config/0`.

  ### Returns

  * `{:ok, rates}` if the rates can be retrieved, or

  * `{:ok, :not_modified}` if the rates are unchanged since the last
    retrieval, or

  * `{:error, reason}` if rates cannot be retrieved.

  ### Example

      Money.ExchangeRates.OpenExchangeRates.get_historic_rates(~D[2026-01-02], Money.ExchangeRates.config())
      #=> {:ok, %{AUD: Decimal.new("1.49"), EUR: Decimal.new("0.96"), USD: Decimal.new("1"), ...}}

  """
  @impl true
  def get_historic_rates(date, config) do
    url = config.retriever_options.url
    app_id = config.retriever_options.app_id
    retrieve_historic_rates(date, url, app_id, config)
  end

  defp retrieve_historic_rates(_date, _url, nil, _config) do
    {:error, app_id_not_configured()}
  end

  @historic_rates "/historical/"
  defp retrieve_historic_rates(date, url, app_id, config) do
    date_string = Date.to_string(date)

    case HTTP.get(
           url <> @historic_rates <> "#{date_string}.json" <> "?app_id=" <> app_id,
           verify_peer: config.verify_peer
         ) do
      {:ok, :not_modified} -> {:ok, :not_modified}
      {:ok, response} -> {:ok, decode_rates(response)}
      error -> error
    end
  end

  defp app_id_not_configured do
    {Money.ExchangeRateError,
     "Open Exchange Rates app_id is not configured. Rates are not retrieved."}
  end
end
