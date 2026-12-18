defmodule Money.ExchangeRates do
  @moduledoc """
  Implements a behaviour and functions to retrieve exchange rates
  from an exchange rate service.

  Configuration for the exchange rate service is defined
  in a `Money.ExchangeRates.Config` struct. A default
  configuration is returned by `Money.ExchangeRates.default_config/0`.

  The default configuration is:

      config :ex_money,
        exchange_rates_retrieve_every: 300_000,
        api_module: Money.ExchangeRates.OpenExchangeRates,
        callback_module: Money.ExchangeRates.Callback,
        preload_historic_rates: nil,
        log_failure: :warning,
        log_info: :info,
        log_success: nil

  These keys are defined as follows:

  * `:exchange_rates_retrieve_every` defines how often the exchange
    rates are retrieved in milliseconds. The default is 5 minutes
    (300,000 milliseconds).

  * `:api_module` identifies the module that does the retrieval of
    exchange rates. This is any module that implements the
    `Money.ExchangeRates` behaviour. The default is
    `Money.ExchangeRates.OpenExchangeRates`.

  * `:callback_module` defines a module that follows the
    `Money.ExchangeRates.Callback` behaviour whereby the functions
    `latest_rates_retrieved/2` and `historic_rates_retrieved/2` are
    invoked after every successful retrieval of exchange rates.
    The default is `Money.ExchangeRates.Callback`.

  * `:preload_historic_rates` defines a date or a date range
    that will be requested when the exchange rate service starts up.
    The date or date range should be specified as either a `Date.t`
    or a `Date.Range.t` or a tuple of `{Date.t, Date.t}` representing
    the `from` and `to` dates for the rates to be retrieved. The
    default is `nil` meaning no historic rates are preloaded.

  * `:log_failure` defines the log level at which API retrieval
    errors are logged. The default is `:warning`.

  * `:log_success` defines the log level at which successful API
    retrieval notifications are logged. The default is `nil` which
    means no logging.

  * `:log_info` defines the log level at which service startup messages
    are logged. The default is `:info`.

  * `:retriever_options` is available for exchange rate retriever
    module developers as a place to add retriever-specific configuration
    information. This information should be added in the `init/1`
    callback in the retriever module. See `Money.ExchangeRates.OpenExchangeRates.init/1`
    for an example.

  Keys can also be configured to retrieve values from environment
  variables. This lookup is done at runtime to facilitate deployment
  strategies. If the value of a configuration key is
  `{:system, "some_string"}` then "some_string" is interpreted as
  an environment variable name which is passed to System.get_env/2.

  An example configuration might be:

      config :ex_money,
        exchange_rates_retrieve_every: {:system, "RETRIEVE_EVERY"},

  ## Open Exchange Rates

  If you plan to use the provided Open Exchange Rates module
  to retrieve exchange rates, then you should also provide the additional
  configuration key for `app_id`:

      config :ex_money,
        open_exchange_rates_app_id: "your_app_id"

  or configure it via environment variable:

      config :ex_money,
        open_exchange_rates_app_id: {:system, "OPEN_EXCHANGE_RATES_APP_ID"}

  The default exchange rate retrieval module is provided in
  `Money.ExchangeRates.OpenExchangeRates` which can be used
  as an example to implement your own retrieval module for
  other services.

  ## Managing the configuration at runtime

  During exchange rate service startup, the function `init/1` is called
  on the configuration exchange rate retrieval module. This module is
  expected to return an updated configuration allowing a developer to
  customise how the configuration is to be managed. See the implementation
  at `Money.ExchangeRates.OpenExchangeRates.init/1` for an example.

  """
  alias Localize.Currency

  @type t :: %{Currency.currency_code() => Decimal.t()}

  @doc """
  Invoked to return the latest exchange rates from the configured
  exchange rate retrieval service.

  * `config` is an `%Money.ExchangeRates.Config{}` struct

  Returns `{:ok, map_of_rates}`, `{:ok, :not_modified}` if the rates
  are unchanged since the last retrieval, or `{:error, reason}`.

  """
  @callback get_latest_rates(config :: Money.ExchangeRates.Config.t()) ::
              {:ok, t() | :not_modified} | {:error, {module(), binary} | binary}

  @doc """
  Invoked to return the historic exchange rates from the configured
  exchange rate retrieval service.

  * `date` is a `Date.t()` used to identify the date for which rates are requested,
    or a `DateTime.t()` that starts a period returned by `c:historic_rates_period/2`

  * `config` is an `%Money.ExchangeRates.Config{}` struct

  Returns `{:ok, map_of_historic_rates}`, `{:ok, :not_modified}` if the
  rates are unchanged since the last retrieval, or `{:error, reason}`.

  """
  @callback get_historic_rates(Date.t() | DateTime.t(), config :: Money.ExchangeRates.Config.t()) ::
              {:ok, t() | :not_modified} | {:error, {module(), binary} | binary}

  @doc """
  Invoked to return the period whose historic exchange rates apply
  at a given moment.

  This callback is optional. When a service implements it, a `DateTime.t()`
  given to `historic_rates/1`, or a range of them given to
  `Money.ExchangeRates.Retriever.historic_rates/2`, has its rates requested
  from `c:get_historic_rates/2` with the start of each period and cached for
  the whole period. Without it, a `DateTime.t()` is taken by its date.

  * `datetime` is a `DateTime.t()` in UTC

  * `config` is an `%Money.ExchangeRates.Config{}` struct

  Returns `{start, finish}`, the period from `start` up to but not
  including `finish` that contains `datetime`, such as its hour for
  hourly rates. `finish` is where the next period starts.

  """
  @callback historic_rates_period(DateTime.t(), config :: Money.ExchangeRates.Config.t()) ::
              {start :: DateTime.t(), finish :: DateTime.t()}

  @doc """
  Given the default configuration, returns an updated configuration at runtime
  during exchange rates service startup.

  This callback is optional. If the callback is not defined, the default
  configuration returned by `Money.ExchangeRates.default_config/0` is used.

  * `config` is the configuration returned by `Money.ExchangeRates.default_config/0`

  The callback is expected to return a `%Money.ExchangeRates.Config.t()` struct
  which may have been updated. The configuration key `:retriever_options` is
  available for any service-specific configuration.

  """
  @callback init(config :: Money.ExchangeRates.Config.t()) :: Money.ExchangeRates.Config.t()
  @optional_callbacks init: 1, historic_rates_period: 2

  alias Money.ExchangeRates.Retriever

  @default_retrieval_interval :never
  @default_callback_module Money.ExchangeRates.Callback
  @default_api_module Money.ExchangeRates.OpenExchangeRates
  @default_cache_module Money.ExchangeRates.Cache.Ets

  @doc """
  Returns the configuration for `ex_money` including the
  configuration merged from the configured exchange rates
  retriever module.

  ### Returns

  * a `t:Money.ExchangeRates.Config.t/0` built from the application
    environment and updated by the retriever module's `c:init/1`.

  ### Example

      Money.ExchangeRates.config().api_module
      #=> Money.ExchangeRates.OpenExchangeRates

  """
  @spec config() :: Money.ExchangeRates.Config.t()
  def config do
    api_module = default_config().api_module

    # `Code.ensure_loaded?/1` must precede `function_exported?/3`: the latter
    # returns `false` for a module that has not yet been loaded, which happens
    # during application startup because the API module is referenced only as
    # an atom from configuration and is therefore not loaded on demand. Without
    # forcing the load the optional `init/1` callback is silently skipped,
    # leaving `retriever_options` as `nil` and crashing the first rate fetch
    # with `{:badmap, nil}`. See https://github.com/ex-money/money/issues/202.
    if Code.ensure_loaded?(api_module) and function_exported?(api_module, :init, 1) do
      api_module.init(default_config())
    else
      default_config()
    end
  end

  defmodule Config do
    @moduledoc """
    The configuration struct for the exchange rates service.

    Holds the resolved retrieval interval, API/callback/cache modules and
    retriever-specific options used by `Money.ExchangeRates.Retriever`. Built
    from application configuration by `Money.ExchangeRates.config/0`.
    """

    @type t :: %__MODULE__{
            retrieve_every: non_neg_integer | nil,
            api_module: module() | nil,
            callback_module: module() | nil,
            log_levels: map(),
            preload_historic_rates: Date.t() | Date.Range.t() | {Date.t(), Date.t()} | nil,
            retriever_options: map() | nil,
            cache_module: module() | nil,
            verify_peer: boolean()
          }

    defstruct retrieve_every: nil,
              api_module: nil,
              callback_module: nil,
              log_levels: %{},
              preload_historic_rates: nil,
              retriever_options: nil,
              cache_module: nil,
              verify_peer: true
  end

  @doc """
  Returns the default configuration for the exchange rates retriever.

  ### Returns

  * a `t:Money.ExchangeRates.Config.t/0` built from the application
    environment, before the retriever module's `c:init/1` updates it.

  ### Example

      Money.ExchangeRates.default_config().retrieve_every
      #=> 300000

  """
  @spec default_config() :: Money.ExchangeRates.Config.t()
  def default_config do
    %Config{
      api_module: Money.get_env(:api_module, @default_api_module, :module),
      callback_module: Money.get_env(:callback_module, @default_callback_module, :module),
      preload_historic_rates: Money.get_env(:preload_historic_rates, nil),
      cache_module: Money.get_env(:exchange_rates_cache_module, @default_cache_module, :module),
      retrieve_every:
        Money.get_env(:exchange_rates_retrieve_every, @default_retrieval_interval, :maybe_integer),
      log_levels: %{
        success: Money.get_env(:log_success, nil),
        failure: Money.get_env(:log_failure, :warning),
        info: Money.get_env(:log_info, :info)
      },
      verify_peer: Money.get_env(:verify_peer, true, :boolean)
    }
  end

  @doc """
  Returns the latest exchange rates.

  This function looks up the latest exchange rates in an ETS table
  called `:exchange_rates`. The actual retrieval of rates is requested
  through `Money.ExchangeRates.Retriever.latest_rates/0`.

  ### Returns

  * `{:ok, rates}` if exchange rates are successfully retrieved. `rates`
    is a map of currency codes to `t:Decimal.t/0` rates, or

  * `{:error, {exception, message}}` if no exchange rates can be returned.

  ### Example

      Money.ExchangeRates.latest_rates()
      #=> {:ok, %{AUD: Decimal.new("1.52"), EUR: Decimal.new("0.92"), USD: Decimal.new("1"), ...}}

  """
  @spec latest_rates() :: {:ok, t()} | {:error, {module(), binary}}
  def latest_rates do
    Retriever.latest_rates()
  end

  @doc """
  Returns historic exchange rates.

  This function looks up the historic exchange rates in an ETS table
  called `:exchange_rates`. The actual retrieval of rates is requested
  through `Money.ExchangeRates.Retriever.historic_rates/1`.

  ### Arguments

  * `date` is a `t:Date.t/0` or any date-compatible map or struct
    (`t:Calendar.date/0`) in the `Calendar.ISO` calendar, or a
    `t:Date.Range.t/0`. A `t:DateTime.t/0` is taken by the period
    containing it if the configured API module implements
    `c:historic_rates_period/2`.

  ### Returns

  * `{:ok, rates}` if exchange rates are successfully retrieved. `rates`
    is a map of currency codes to `t:Decimal.t/0` rates, or

  * `{:error, {exception, message}}` if no exchange rates can be returned.

  * For a `t:Date.Range.t/0`, a list of those results, one per date.

  ### Example

      Money.ExchangeRates.historic_rates(~D[2026-01-02])
      #=> {:ok, %{AUD: Decimal.new("1.49"), EUR: Decimal.new("0.96"), USD: Decimal.new("1"), ...}}

  """
  @spec historic_rates(Calendar.date() | DateTime.t()) ::
          {:ok, t()} | {:error, {module(), binary}}
  @spec historic_rates(Date.Range.t()) ::
          [{:ok, t()} | {:error, {module(), binary}}] | {:error, {module(), binary}}
  def historic_rates(date) do
    Retriever.historic_rates(date)
  end

  @doc """
  Returns whether the latest exchange rates are available.

  ### Returns

  * `true` if the latest exchange rates have been retrieved and the
    exchange rate service is running, or

  * `false` otherwise.

  ### Example

      Money.ExchangeRates.latest_rates_available?()
      #=> true

  """
  @spec latest_rates_available?() :: boolean
  def latest_rates_available? do
    Retriever.latest_rates_available?()
  end

  @doc """
  Returns the timestamp of the last successful retrieval of exchange rates or
  `{:error, reason}` if no timestamp is known.

  ### Returns

  * `{:ok, datetime}` with the timestamp of the last successful
    retrieval of exchange rates, or

  * `{:error, {exception, message}}`.

  ### Examples

      Money.ExchangeRates.last_updated
      #> {:ok,
       %DateTime{calendar: Calendar.ISO, day: 20, hour: 12, microsecond: {731942, 6},
        minute: 36, month: 11, second: 6, std_offset: 0, time_zone: "Etc/UTC",
        utc_offset: 0, year: 2016, zone_abbr: "UTC"}}

  """
  @spec last_updated() :: {:ok, DateTime.t()} | {:error, {module(), binary}}
  def last_updated do
    Retriever.last_updated()
  end
end
