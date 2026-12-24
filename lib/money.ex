defmodule Money do
  @moduledoc """
  Money implements a set of functions to store, retrieve, convert and perform
  arithmetic on a `t:Money.t/0` type that is composed of a currency code and
  a decimal currency amount.

  Money is very opinionated in the interests of serving as a dependable library
  that can underpin accounting and financial applications.

  This opinion expressed by ensuring that:

  1. Money must always have both a amount and a currency code.

  2. The currency code must always be valid.

  3. Money arithmetic can only be performed when both operands are of the
     same currency.

  4. Money amounts are represented as a `Decimal`.

  5. Money is serialised to the database as a custom Postgres composite type
     that includes both the amount and the currency. Therefore for Ecto
     serialization Postgres is assumed as the data store. Serialization is
     entirely optional and Ecto is not a package dependency.

  6. All arithmetic functions work in fixed point decimal.  No rounding
     occurs automatically (unless expressly called out for a function).

  7. Explicit rounding obeys the rounding rules for a given currency.  The
     rounding rules are defined by the Unicode consortium in its CLDR
     repository as implemented by the hex package `localize`.  These rules
     define the number of fractional digits for a currency and the rounding
     increment where appropriate.

  ### Digital tokens

  Digital tokens (crypto currencies) need the optional package
  `:digital_token`. Without it, the name or identifier of a token is an
  unknown currency.

  `Money` checks for the package when it is compiled, not when it runs, and
  Mix does not recompile `ex_money` when another dependency is added or
  removed. After adding or removing `:digital_token` in a project that is
  already built, run `mix deps.clean ex_money --build` and compile again.
  Otherwise tokens stay unknown after it is added, and functions such as
  `Money.new/3` and `Money.parse/2` can raise after it is removed. See
  [Digital tokens](readme.html#digital-tokens) in the README.

  """

  import Kernel, except: [round: 1, abs: 1]

  @typedoc """
  A value that can reference a currency. This is either:

  * An atom — an ISO 4217 currency code (e.g. `:USD`) or a custom/private-use
    currency code registered via `Money.Currency.new/2` (e.g. `:XBT`).

  * A binary — either a string form of an ISO code (e.g. `"USD"`), a digital
    token short name (e.g. `"BTC"`), or a 9-character ISO 24165 digital
    token identifier (DTI).

  """
  @type currency_reference :: atom() | String.t()

  @typedoc """
  Money is composed of an atom representation of an ISO4217 currency code or a custom
  currency code and a `Decimal` representation of an amount.
  """
  @type t :: %Money{
          currency: currency_reference(),
          amount: Decimal.t(),
          format_options: Keyword.t()
        }

  @typedoc """
  An amount can be expressed as a float, an integer,
  a Decimal or a string (which is converted to a Decimal)

  """
  @type amount :: float() | integer() | Decimal.t() | String.t()

  @typedoc """
  A multiplier or divisor applied to a money amount by `mult/2`,
  `mult!/2`, `div/2` and `div!/2`.

  """
  @type multiplier :: number() | Decimal.t()

  @enforce_keys [:currency, :amount]
  defstruct currency: nil, amount: nil, format_options: []

  # Default mode for rounding is :half_even, also known
  # as bankers rounding
  @default_rounding_mode :half_even
  @rounding_modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  # The bounds of Decimal's default context, its `emax` and `etiny`: an
  # amount with an exponent outside them is not rounded, so the integers
  # that rounding computes stay small.
  @maximum_exponent 6144
  @minimum_exponent -6176

  alias Money.ExchangeRates

  @spec known_currencies() :: [atom(), ...]
  def known_currencies do
    Localize.Currency.known_currency_codes() ++ Money.Currency.Store.codes()
  end

  defdelegate known_current_currencies, to: Money.Currency
  defdelegate known_historic_currencies, to: Money.Currency
  defdelegate known_tender_currencies, to: Money.Currency

  @doc false
  defguard is_currency_code(currency_code)
           when is_atom(currency_code) or is_binary(currency_code)

  @doc false
  defguard is_digital_token(token_id)
           when is_binary(token_id) and byte_size(token_id) == 9

  @doc """
  Returns a `t:Money.t/0` from a currency code and a currency amount or
  an error tuple of the form `{:error, {exception, message}}`.

  ### Arguments

  * `currency_code` is an [ISO4217](https://en.wikipedia.org/wiki/ISO_4217)
    binary or atom currency code or an
    [ISO 24165](https://www.iso.org/standard/80601.html) token identifier or shortname.

  * `amount` is an integer, string or Decimal money amount.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any known locale.  The locale is used to normalize any
    binary (String) amounts to a form that can be consumed by `Decimal.new/1`.
    This consists of removing any localised grouping characters and replacing
    the localised decimal separator with a ".".
    The default is `Localize.get_locale/0`.

  * `:separators` selects which of the available symbol
    sets should be used when attempting to parse a string into a number.
    The default is `:standard`. Some limited locales have an alternative `:us`
    variant that can be used. See `Localize.Number.Symbol.number_symbols_for/2`
    for the symbols supported for a given locale and number system.

  * `:dti_type` specifies the digital token type when the currency code
    is a digital token short name or long name that maps to more than one
    token identifier. One of `:native`, `:auxiliary`, `:distributed`, or
    `:fungible`. When not specified, the lookup tries each type in priority
    order: `:native`, `:auxiliary`, `:distributed`, `:fungible`. The first
    match wins. This option is only relevant for digital tokens and is
    ignored for ISO 4217 currencies.

  * Any other options are considered as formatting options to
    be applied by default when calling `Money.to_string/2`.

  Note that the `currency_code` and `amount` arguments can be supplied in
  either order,

  ### Returns

  * a `t:Money.t/0`, or

  * `{:error, {exception, message}}` if the currency or amount is invalid, or

  * `{:error, exception}` if the `:locale` is invalid, or, for a string
    amount, if its data is not installed
    (`Localize.LocaleNotFoundInCacheError`).

  ### Examples

      iex> Money.new(:USD, 100)
      Money.new(:USD, "100")

      iex> Money.new(100, :USD)
      Money.new(:USD, "100")

      iex> Money.new("USD", 100)
      Money.new(:USD, "100")

      iex> Money.new("thb", 500)
      Money.new(:THB, "500")

      iex> Money.new("EUR", Decimal.new(100))
      Money.new(:EUR, "100")

      iex> Money.new(:EUR, "100.30")
      Money.new(:EUR, "100.30")

      iex> Money.new(:EUR, "100.30", fractional_digits: 4)
      Money.new(:EUR, "100.30", fractional_digits: 4)

      iex> Money.new(:XYZZ, 100)
      {:error, {Money.UnknownCurrencyError, "The currency :XYZZ is not known."}}

      iex> Money.new("1.000,99", :EUR, locale: "de")
      Money.new(:EUR, "1000.99")

      iex> Money.new 123.445, :USD
      {:error,
       {Money.InvalidAmountError,
        "Float amounts are not supported in new/2 due to potential " <>
        "rounding and precision issues.  If absolutely required, " <>
        "use Money.from_float/2"}}

  """
  @spec new(
          amount | currency_reference(),
          amount | currency_reference(),
          Keyword.t()
        ) ::
          Money.t() | {:error, {module(), String.t()}} | {:error, Exception.t()}

  def new(currency_code, amount, options \\ [])

  def new(_currency_code, _amount, options) when not is_list(options) do
    {:error, invalid_options_error(options)}
  end

  # For integer amounts

  def new(currency_code, amount, options)
      when is_currency_code(currency_code) and is_integer(amount) do
    case validate_currency(currency_code, options) do
      {:ok, code} ->
        format_options = extract_format_options(options)
        %Money{amount: Decimal.new(amount), currency: code, format_options: format_options}

      {:error, {Money.UnknownCurrencyError, message}} ->
        {:error, {Money.UnknownCurrencyError, message}}
    end
  end

  def new(amount, currency_code, options)
      when is_currency_code(currency_code) and is_integer(amount) do
    new(currency_code, amount, options)
  end

  # For Decimal amouonts

  def new(currency_code, %Decimal{} = amount, options) when is_currency_code(currency_code) do
    with {:ok, amount} <- validate_not_nan_or_inf(amount),
         {:ok, code} <- validate_currency(currency_code, options) do
      format_options = extract_format_options(options)
      %Money{amount: amount, currency: code, format_options: format_options}
    else
      {:error, {Money.UnknownCurrencyError, message}} ->
        {:error, {Money.UnknownCurrencyError, message}}

      {:error, {Money.InvalidAmountError, message}} ->
        {:error, {Money.InvalidAmountError, message}}
    end
  end

  def new(%Decimal{} = amount, currency_code, options) when is_currency_code(currency_code) do
    new(currency_code, amount, options)
  end

  # For Float amounts

  def new(_currency_code, amount, _options) when is_float(amount) do
    {:error,
     {Money.InvalidAmountError,
      "Float amounts are not supported in new/2 due to potential rounding " <>
        "and precision issues.  If absolutely required, use Money.from_float/2"}}
  end

  def new(amount, _currency_code, _options) when is_float(amount) do
    {:error,
     {Money.InvalidAmountError,
      "Float amounts are not supported in new/2 due to potential rounding " <>
        "and precision issues.  If absolutely required, use Money.from_float/2"}}
  end

  # These clauses deal with invalid currency codes or amounts

  def new(currency_code, amount, _options) when is_integer(amount) do
    {:error, unknown_currency_error(currency_code)}
  end

  def new(amount, currency_code, _options) when is_integer(amount) do
    {:error, unknown_currency_error(currency_code)}
  end

  def new(currency_code, %Decimal{} = _amount, _options) do
    {:error, unknown_currency_error(currency_code)}
  end

  def new(%Decimal{} = _amount, currency_code, _options) do
    {:error, unknown_currency_error(currency_code)}
  end

  # Last chance saloon, see if we can parse either parameter
  # as a Decimal

  def new(param_a, param_b, options) do
    # An invalid `:locale` option means neither parameter could ever be
    # parsed as a localized amount, so surface the locale error rather
    # than falling through to the generic "unable to create money" error
    # which would hide the real cause.
    with {:ok, _locale} <- validate_locale_option(options) do
      case string_amount(param_a, param_b, options) do
        {:ok, currency, decimal} -> new(currency, decimal, options)
        {:error, _locale_not_installed} = error -> error
        :error -> {:error, invalid_money_error(param_a, param_b)}
      end
    end
  end

  # Localize exceptions are semantic and structured (for example
  # `%Localize.InvalidLocaleError{locale_id: id}` with a lazily localized
  # `message/1`), so an invalid locale error is returned as the exception
  # struct itself rather than flattened into a `{module, message}` tuple.
  # Flattening would discard the semantic fields and freeze the localized
  # message in whatever locale was current at error time.
  defp validate_locale_option(options) do
    case Keyword.get(options, :locale) do
      nil -> {:ok, nil}
      locale -> Localize.validate_locale(locale)
    end
  end

  defp validate_not_nan_or_inf(%Decimal{} = amount) do
    if Decimal.nan?(amount) or Decimal.inf?(amount) do
      {:error, {Money.InvalidAmountError, "Invalid money amount. Found #{inspect(amount)}."}}
    else
      {:ok, amount}
    end
  end

  defp extract_format_options(options) do
    options
    |> Keyword.delete(:locale)
    |> Keyword.delete(:backend)
    |> Keyword.delete(:default_currency)
    |> Keyword.delete(:separators)
    |> Keyword.delete(:dti_type)
  end

  @doc """
  Returns a `t:Money.t/0` from a currency code and a currency amount. Raises an
  exception if the current code is invalid.

  ### Arguments

  * `currency_code` is an [ISO4217](https://en.wikipedia.org/wiki/ISO_4217)
    binary or atom currency code or an
    [ISO 24165](https://www.iso.org/standard/80601.html) token identifier or shortname.

  * `amount` is an integer, float or Decimal

  * `options` is a keyword list of options. See `Money.new/3`.

  ### Options

  The options are those of `Money.new/3`.

  ### Returns

  * a `t:Money.t/0`, or

  * raises an exception if the currency or amount is invalid.

  ### Examples

      Money.new!(:XYZZ, 100)
      ** (Money.UnknownCurrencyError) Currency :XYZZ is not known
        (ex_money) lib/money.ex:177: Money.new!/2

  """
  @spec new!(
          amount | currency_reference(),
          amount | currency_reference(),
          Keyword.t()
        ) ::
          Money.t() | no_return()

  def new!(currency_code, amount, options \\ [])

  def new!(currency_code, amount, options)
      when is_binary(currency_code) or is_atom(currency_code) do
    case new(currency_code, amount, options) do
      {:error, %{__exception__: true} = exception} -> raise exception
      {:error, {exception, message}} -> raise exception, message
      %Money{} = money -> money
    end
  end

  def new!(amount, currency_code, options)
      when (is_binary(currency_code) or is_atom(currency_code)) and is_number(amount) do
    new!(currency_code, amount, options)
  end

  def new!(%Decimal{} = amount, currency_code, options)
      when is_binary(currency_code) or is_atom(currency_code) do
    new!(currency_code, amount, options)
  end

  # Note: a clause `new!(currency_code, %Decimal{} = amount, options)` is not
  # needed (and was removed): the first clause's guard on `currency_code`
  # already matches that call shape.

  @doc """
  Returns a `t:Money.t/0` from a currency code and a float amount, or
  an error tuple of the form `{:error, {exception, message}}`.

  Floats are fraught with danger in computer arithmetic due to the
  unexpected loss of precision during rounding. The IEEE754 standard
  indicates that a number with a precision of 16 digits should
  round-trip convert without loss of fidelity. This function supports
  numbers with a precision up to 15 digits and will error if the
  provided amount is outside that range.

  **Note** that `Money` cannot detect lack of precision or rounding errors
  introduced upstream. This function therefore should be used with
  great care and its use should be considered potentially harmful.

  ### Arguments

  * `currency_code` is an [ISO4217](https://en.wikipedia.org/wiki/ISO_4217)
    binary or atom currency code or an
    [ISO 24165](https://www.iso.org/standard/80601.html) token identifier or shortname.

  * `amount` is a float

  * `options` is a keyword list of options passed
    to `Money.new/3`. The default is `[]`.

  ### Options

  The options are those of `Money.new/3`.

  ### Returns

  * a `t:Money.t/0`, or

  * `{:error, {exception, message}}` if the currency is invalid or the
    amount has more than 15 digits of precision.

  ### Examples

      iex> Money.from_float 1.23456, :USD
      Money.new(:USD, "1.23456")

      iex> Money.from_float 1.234567890987656, :USD
      {:error,
        {Money.InvalidAmountError,
          "The precision of the float 1.234567890987656 is " <>
          "greater than 15 which could lead to unexpected results. " <>
          "Reduce the precision or call Money.new/2 with a Decimal or String amount"}}

  """
  @doc since: "2.0.0"
  @max_precision_allowed 15
  @spec from_float(
          float | currency_reference(),
          float | currency_reference(),
          Keyword.t()
        ) ::
          Money.t() | {:error, {module(), String.t()}}

  def from_float(currency_code, amount, options \\ [])

  def from_float(_currency_code, _amount, options) when not is_list(options) do
    {:error, invalid_options_error(options)}
  end

  def from_float(currency_code, amount, options)
      when (is_binary(currency_code) or is_atom(currency_code)) and is_float(amount) do
    if Localize.Utils.Digits.number_of_digits(amount) <= @max_precision_allowed do
      new(currency_code, Decimal.from_float(amount), options)
    else
      {:error,
       {Money.InvalidAmountError,
        "The precision of the float #{inspect(amount)} " <>
          "is greater than #{inspect(@max_precision_allowed)} " <>
          "which could lead to unexpected results. Reduce the " <>
          "precision or call Money.new/2 with a Decimal or String amount"}}
    end
  end

  def from_float(amount, currency_code, options)
      when (is_binary(currency_code) or is_atom(currency_code)) and is_float(amount) do
    from_float(currency_code, amount, options)
  end

  def from_float(currency_code, amount, _options) when is_float(amount) do
    {:error, unknown_currency_error(currency_code)}
  end

  def from_float(amount, currency_code, _options) when is_float(amount) do
    {:error, unknown_currency_error(currency_code)}
  end

  def from_float(param_a, param_b, _options) do
    {:error,
     {Money.InvalidAmountError,
      "Cannot create money from #{inspect(param_a)} and #{inspect(param_b)}: " <>
        "a float amount is expected"}}
  end

  @doc """
  Returns a `t:Money.t/0` from a currency code and a float amount, or
  raises an exception if the currency code is invalid.

  See `Money.from_float/2` for further information.

  **Note** that `Money` cannot detect lack of precision or rounding errors
  introduced upstream. This function therefore should be used with
  great care and its use should be considered potentially harmful.

  ### Arguments

  * `currency_code` is an [ISO4217](https://en.wikipedia.org/wiki/ISO_4217)
    binary or atom currency code or an
    [ISO 24165](https://www.iso.org/standard/80601.html) token identifier or shortname.

  * `amount` is a float.

  * `options` is a keyword list of options passed
    to `Money.new/3`. The default is `[]`.

  ### Options

  The options are those of `Money.new/3`.

  ### Returns

  * a `t:Money.t/0`, or

  * raises an exception if the currency is invalid or the amount has
    more than 15 digits of precision.

  ### Examples

      iex> Money.from_float!(:USD, 1.234)
      Money.new(:USD, "1.234")

      Money.from_float!(:USD, 1.234567890987654)
      #=> ** (Money.InvalidAmountError) The precision of the float 1.234567890987654 is greater than 15 which could lead to unexpected results. Reduce the precision or call Money.new/2 with a Decimal or String amount
          (ex_money) lib/money.ex:293: Money.from_float!/2

  """
  @doc since: "2.0.0"
  @spec from_float!(currency_reference(), float, Keyword.t()) :: Money.t() | no_return()

  def from_float!(currency_code, amount, options \\ []) do
    case from_float(currency_code, amount, options) do
      {:error, {exception, reason}} -> raise exception, reason
      money -> money
    end
  end

  @doc """
  Add format options to a `t:Money.t/0`.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  * `options` is a keyword list of options. These
    options are used when calling `Money.to_string/2`.
    The default is `[]`.

  ### Options

  The options are those of `Money.to_string/2`.

  ### Returns

  * a `t:Money.t/0` with the given format options applied, or

  * `{:error, {exception, message}}` if `money` is not a money or
    `options` is not a list.

  ### Example

      iex> Money.put_format_options(Money.new(:USD, 100), currency_symbol: :iso)
      Money.new(:USD, "100", currency_symbol: :iso)

  """

  @doc since: "5.5.0"
  @spec put_format_options(Money.t(), Keyword.t()) :: Money.t() | {:error, {module(), String.t()}}
  def put_format_options(%Money{} = money, options) when is_list(options) do
    %{money | format_options: options}
  end

  def put_format_options(%Money{}, options) do
    {:error, invalid_options_error(options)}
  end

  def put_format_options(money, _options) do
    {:error, invalid_error(:not_money, "put format options on", money)}
  end

  @doc """
  Parse a string and return a `t:Money.t/0` or an error.

  The string to be parsed is required to have a currency
  code and an amount.  The currency code may be placed
  before the amount or after, but not both.

  Parsing is strict.  Additional text surrounding the
  currency code and amount will cause the parse to
  fail.

  The amount is read by
  `Localize.Number.Parser.parse_currency_amount/2`: a sign
  may stand before the currency, between it and the amount
  or after the amount, accounting parentheses negate it, and
  it is read with the separators the locale uses for that
  currency, or those named by the `:separators` option.

  ### Arguments

  * `string` is a string to be parsed

  * `options` is a keyword list of options that is
    passed to `Money.new/3` with the exception of
    the options listed below

  ### Options

  * `:locale` is any valid locale returned by `Localize.supported_locales/0`
    or a `Localize.LanguageTag` struct.
    The default is `Localize.get_locale/0`.

  * `:only` is an `atom` or list of `atoms` representing the
    currencies or currency types to be considered for a match.
    The equates to a list of acceptable currencies for parsing.
    See the notes below for currency types.

  * `:except` is an `atom` or list of `atoms` representing the
    currencies or currency types to be not considered for a match.
    This equates to a list of unacceptable currencies for parsing.
    See the notes below for currency types.

  * `:fuzzy` is a float greater than `0.0` and less than or
    equal to `1.0` which is used as input to the
    `String.jaro_distance/2` to determine is the provided
    currency string is *close enough* to a known currency
    string for it to identify definitively a currency code.
    It is recommended to use numbers greater than `0.8` in
    order to reduce false positives.

  * `:default_currency` is any valid currency code or `false`
    that will used if no currency code, symbol or description is
    indentified in the parsed string. The default is `nil`
    which means that the default currency associated with
    the `:locale` option will be used. If `false` then the
    currency associated with the `:locale` option will not be
    used and an error will be returned if there is no currency
    in the string being parsed.

  ### Returns

  * a `t:Money.t/0` if parsing is successful, or

  * `{:error, {exception, reason}}` if an error is
    detected, or

  * `{:error, exception}` if the `:locale` is invalid or its
    data is not installed (`Localize.LocaleNotFoundInCacheError`).
    Parsing never reads with another locale's data, which
    `en-AU` "$5" would read as US dollars.

  ### Notes

  The `:only` and `:except` options accept a list of
  currency codes and/or currency types.  The following
  types are recognised.

  If both `:only` and `:except` are specified,
  the `:except` entries take priority - that means
  any entries in `:except` are removed from the `:only`
  entries.

    * `:all`, the default, considers all currencies.

    * `:current` considers those currencies that have a `:to`
      date of nil and which also is a known ISO4217 currency.

    * `:historic` is the opposite of `:current`.

    * `:tender` considers currencies that are legal tender.

    * `:unannotated` considers currencies that don't have
      "(some string)" in their names.  These are usually
      financial instruments.

  ### Examples

      iex> Money.parse("USD 100")
      Money.new(:USD, "100")

      iex> Money.parse "USD 100,00", locale: "de"
      Money.new(:USD, "100.00")

      iex> Money.parse("100 USD")
      Money.new(:USD, "100")

      iex> Money.parse("100 eurosports", fuzzy: 0.8)
      Money.new(:EUR, "100")

      iex> Money.parse("100", default_currency: :EUR)
      Money.new(:EUR, "100")

      iex> Money.parse("100 eurosports", fuzzy: 0.9)
      {:error, {Money.UnknownCurrencyError, "The currency \\"eurosports\\" is unknown or not supported"}}

      iex> Money.parse("100 afghan afghanis")
      Money.new(:AFN, "100")

      iex> Money.parse("100", default_currency: false)
      {:error, {Money.Invalid,
        "A currency code, symbol or description must be specified but was not found in \\"100\\""}}

      iex> Money.parse("USD 100 with trailing text")
      {:error, {Money.ParseError, "Could not parse \\"USD 100 with trailing text\\"."}}

  """
  @doc since: "3.2.0"
  @spec parse(String.t(), Keyword.t()) ::
          Money.t() | {:error, {module(), String.t()}} | {:error, Exception.t()}

  def parse(string, options \\ [])

  def parse(_string, options) when not is_list(options) do
    {:error, invalid_options_error(options)}
  end

  def parse(string, options) do
    {only_filter, options} =
      Keyword.pop(options, :only, Keyword.get(options, :currency_filter, [:all]))

    {except_filter, options} = Keyword.pop(options, :except, [])
    {fuzzy, options} = Keyword.pop(options, :fuzzy, nil)

    parse_options =
      options
      |> Keyword.take([:locale, :separators])
      |> Keyword.put_new_lazy(:locale, &Localize.get_locale/0)
      |> Keyword.merge(
        only: normalize_filter(only_filter),
        except: normalize_filter(except_filter),
        fuzzy: fuzzy
      )
      |> put_token_resolver(fuzzy)
      |> put_default_currency(Keyword.get(options, :default_currency))

    string
    |> Localize.Number.Parser.parse_currency_amount(parse_options)
    |> parsed_money(string, parse_options, options)
  end

  defp parsed_money({:ok, {currency, amount}}, _string, _parse_options, options) do
    Money.new(currency, amount, options)
  end

  # No currency was in the string and `options[:default_currency]` is `nil`,
  # so the currency is the locale's.
  defp parsed_money(
         {:error, %Localize.ParseError{reason: :missing_currency}},
         string,
         parse_options,
         options
       ) do
    missing_currency(Keyword.get(options, :default_currency), string, parse_options, options)
  end

  defp parsed_money({:error, error}, string, _parse_options, _options) do
    parse_error(error, string)
  end

  defp missing_currency(nil, string, parse_options, options) do
    with {:ok, locale} <- Localize.validate_locale(parse_options[:locale]),
         {:ok, currency} <- Localize.Currency.currency_from_locale(locale) do
      parse_options = Keyword.put(parse_options, :default_currency, currency)

      string
      |> Localize.Number.Parser.parse_currency_amount(parse_options)
      |> parsed_money(string, parse_options, options)
    end
  end

  # `options[:default_currency] == false` means do not derive the currency
  # from the locale.
  defp missing_currency(_false, string, _parse_options, _options) do
    {:error,
     {Money.Invalid,
      "A currency code, symbol or description must be specified but " <>
        "was not found in #{inspect(string)}"}}
  end

  defp parse_error(%Localize.UnknownCurrencyError{currency: currency}, _string) do
    {:error, currency_text_error(currency)}
  end

  # The currency was found but its amount is not a number in the locale.
  defp parse_error(%Localize.InvalidAmountError{currency: currency, amount: amount}, _string) do
    {:error, invalid_money_error(currency, amount)}
  end

  defp parse_error(%Localize.InvalidValueError{context: "option :fuzzy", value: fuzzy}, _string) do
    {:error,
     {ArgumentError, "option :fuzzy must be a number > 0.0 and <= 1.0. Found #{inspect(fuzzy)}"}}
  end

  defp parse_error(%Localize.ParseError{}, string) do
    {:error, {Money.ParseError, "Could not parse #{inspect(string)}."}}
  end

  defp parse_error(exception, _string) do
    {:error, exception}
  end

  defp put_default_currency(parse_options, default) when default in [nil, false] do
    parse_options
  end

  defp put_default_currency(parse_options, default) do
    Keyword.put(parse_options, :default_currency, default)
  end

  # `:digital_token` is an optional dependency, so everything that calls it
  # is compiled only where it is present. Without it no text names a token.
  # Mix does not recompile `ex_money` when a project adds or removes it, so
  # the project has to: see "Digital tokens" in the README.
  if Code.ensure_loaded?(DigitalToken) do
    # Currency text that is a digital token name several tokens share says so,
    # rather than that the currency is unknown.
    defp currency_text_error(text) do
      case shared_token_name(text) do
        {:error, error} -> error
        _other -> unknown_currency_error(text)
      end
    end

    defp shared_token_name(text) do
      if Localize.Currency.known_currency_code?(text) do
        :error
      else
        token_id(text, [])
      end
    end

    # Currency text may name a digital token, and text that names both a
    # token and an ISO 4217 currency, as `₮` names Tether and the tugrik, is
    # refused. As before, tokens are not tried for a fuzzy match.
    defp put_token_resolver(parse_options, nil) do
      Keyword.put(parse_options, :caller_currency, &token_currency/1)
    end

    defp put_token_resolver(parse_options, _fuzzy) do
      parse_options
    end

    # An ISO 4217 code names its currency, as it does to `Money.new/3`, even
    # where a digital token has the same short name: 20 of them do, among
    # them `EUR`, `MNT` and `NOK`. Other text, such as a symbol, that names
    # both a token and an ISO 4217 currency is refused by Localize.
    defp token_currency(text) do
      if Localize.Currency.known_currency_code?(text) do
        :error
      else
        maybe_token(text)
      end
    end

    # Currency text that names a digital token by its id, its name or its
    # symbol. The symbol is the one `to_string/2` writes, so "₿1.234" parses
    # back.
    defp maybe_token(text) do
      case token_id(text, []) do
        {:ok, token_id} -> {:ok, token_id}
        {:error, _shared_name} -> :error
        :error -> token_by_symbol(text)
      end
    end

    # A token identifier names its token. A name names a token when one token
    # alone has it, or one native token among those that do: "BTC" is Bitcoin,
    # though wrapped bitcoins on other chains share the name. Otherwise it
    # names none rather than whichever is first in digital_token's index:
    # "ETH" names thirteen native tokens and "USDT" one per chain.
    defp token_id(name, options) do
      case DigitalToken.validate_token(name, options) do
        {:ok, ^name} -> {:ok, name}
        {:ok, _first_of_its_name} -> one_token(name, Keyword.get(options, :dti_type))
        {:error, _unknown} -> :error
      end
    end

    defp one_token(name, dti_type) do
      candidates = token_candidates(name, dti_type)
      natives = for {token_id, :native} <- candidates, do: token_id
      one_token(candidates, natives, name)
    end

    defp one_token([{token_id, _type}], _natives, _name) do
      {:ok, token_id}
    end

    defp one_token(_candidates, [token_id], _name) do
      {:ok, token_id}
    end

    defp one_token(candidates, _natives, name) do
      {:error, shared_token_name_error(name, length(candidates))}
    end

    defp token_candidates(name, nil) do
      DigitalToken.search(name)
    end

    defp token_candidates(name, dti_type) do
      DigitalToken.search(name, dti_type)
    end

    defp shared_token_name_error(name, count) do
      {Money.UnknownCurrencyError,
       "The currency #{inspect(name)} names #{count} digital tokens, " <>
         "so it is not read as any one of them"}
    end

    # No two tokens share a symbol in the data. Were two ever to, the symbol
    # would name neither rather than one of them by chance.
    defp token_by_symbol(text) do
      token_ids =
        for {token_id, symbol} <- DigitalToken.symbols(),
            symbol == text,
            do: token_id

      case token_ids do
        [token_id] -> {:ok, token_id}
        _none_or_several -> :error
      end
    end

    defp digital_token?(currency) do
      match?({:ok, _token_id}, token_id(currency, []))
    end

    defp digital_token_symbol(token_id) do
      Map.get(DigitalToken.symbols(), token_id) || digital_token_short_name(token_id)
    end

    @doc false
    @spec digital_token_short_name(String.t()) :: String.t()
    def digital_token_short_name(token_id) do
      case DigitalToken.short_name(token_id) do
        {:ok, name} -> name
        _no_name -> token_id
      end
    end

    defp validate_digital_token(currency_code, options, original_error) do
      case token_id(currency_code, options) do
        {:ok, token_id} -> {:ok, token_id}
        {:error, _shared_name} = error -> error
        :error -> {:error, original_error}
      end
    end
  else
    defp currency_text_error(text) do
      unknown_currency_error(text)
    end

    defp put_token_resolver(parse_options, _fuzzy) do
      parse_options
    end

    defp digital_token?(_currency) do
      false
    end

    defp digital_token_symbol(token_id) do
      token_id
    end

    @doc false
    @spec digital_token_short_name(String.t()) :: String.t()
    def digital_token_short_name(token_id) do
      token_id
    end

    defp validate_digital_token(_currency_code, _options, original_error) do
      {:error, original_error}
    end
  end

  @doc """
  Returns a formatted string representation of a `t:Money.t/0`.

  Formatting is performed according to the rules defined by CLDR. See
  `Localize.Number.to_string/2` for formatting options.  The default is to format
  as a currency which applies the appropriate rounding and fractional digits
  for the currency.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  * `options` is a keyword list, or a `t:Localize.Number.Format.Options.t/0`
    struct returned by `Localize.Number.Format.Options.validate_options/2`
    with `currency:` set to the currency of `money`. A struct for any other
    currency returns an error.

  ### Returns

  * `{:ok, string}` or

  * `{:error, reason}`.

  ### Options

  * `currency_symbol`: Allows overriding a currency symbol. The alternatives
    are:
    * `:iso` the ISO currency code will be used instead of the default
      currency symbol.
    * `:narrow` uses the narrow symbol defined for the locale. The same
      narrow symbol can be defined for more than one currency and therefore this
      should be used with care. If no narrow symbol is defined, the standard
      symbol is used.
    * `:symbol` uses the standard symbol defined in CLDR. A symbol is unique
      for each currency and can be safely used.
    * "string" uses `string` as the currency symbol
    * `:standard` (the default and recommended) uses the CLDR-defined symbol
      based upon the currency format for the locale.
    * `:none` means format the amount without any currency symbol.

  * `:no_fraction_if_integer` is a boolean which, if `true`, will set `:fractional_digits`
    to `0` if the money value is an integer value.

  * `:currency_digits` is `:accounting` (the default) to format with the
    decimal digits CLDR defines for the currency, `:cash` to format with its
    cash digits and round to its cash increment, `:iso` to format with its
    ISO 4217 digits, or an integer number of digits from `0` to `6143`. The
    values and the default are those of `Money.round/2`, so a rounded money
    is formatted as it was rounded. `:fractional_digits`,
    `:min_fractional_digits` and `:max_fractional_digits` still set the
    number of digits shown.

  * Any other options are passed to `Localize.Number.to_string/2`.

  ### Examples

      iex> Money.to_string Money.new(:USD, 1234)
      {:ok, "$1,234.00"}

      iex> Money.to_string Money.new(:USD, 1234), no_fraction_if_integer: true
      {:ok, "$1,234"}

      iex> Money.to_string Money.new(:JPY, 1234)
      {:ok, "¥1,234"}

      iex> Money.to_string Money.new(:THB, 1234)
      {:ok, "THB 1,234.00"}

      iex> Money.to_string Money.new(:THB, 1234, fractional_digits: 4)
      {:ok, "THB 1,234.0000"}

      iex> Money.to_string Money.new(:DKK, "1.30"), currency_digits: :cash
      {:ok, "DKK 1.50"}

      iex> Money.to_string Money.new(:USD, "1.234"), currency_digits: 3
      {:ok, "$1.234"}

      iex> Money.to_string Money.new(:USD, 1234), format: :long
      {:ok, "1,234.00 US dollars"}

      iex> Money.to_string(Money.new(:EUR, "100"), locale: "bn")
      {:ok, "১০০.০০€"}

  """
  @spec to_string(Money.t(), Keyword.t() | Localize.Number.Format.Options.t()) ::
          {:ok, String.t()} | {:error, {module, String.t()}} | {:error, Exception.t()}

  def to_string(money, options \\ [])

  def to_string(%Money{amount: amount}, _options) when not is_struct(amount, Decimal) do
    {:error, invalid_amount_error(amount)}
  end

  def to_string(%Money{currency: {:token, _token_id}}, options) when is_list(options) do
    {:error, token_format_error()}
  end

  def to_string(%Money{currency: token_id} = money, options)
      when is_digital_token(token_id) and is_list(options) do
    symbol = digital_token_symbol(token_id)
    formatted = Decimal.to_string(money.amount, :normal)
    {:ok, "#{symbol}#{formatted}"}
  end

  def to_string(%Money{} = money, options) when is_list(options) do
    default_options = [currency: currency_for_format(money.currency)]
    format_options = Map.get(money, :format_options, [])

    with {:ok, _locale} <- validate_locale_option(options) do
      options =
        default_options
        |> Keyword.merge(format_options)
        |> Keyword.merge(options)
        |> maybe_no_fractional_digits(money)
        |> translate_format_option()

      Localize.Number.to_string(money.amount, options)
    end
  end

  # The struct holds the symbol, pattern and digits resolved for one
  # currency, so it can only format money in that currency.
  def to_string(
        %Money{currency: code} = money,
        %Localize.Number.Format.Options{currency: %Localize.Currency{code: code}} = options
      ) do
    options =
      if integer?(money) && money.format_options[:no_fraction_if_integer] do
        %{options | fractional_digits: 0}
      else
        options
      end

    Localize.Number.to_string(money.amount, options)
  end

  def to_string(%Money{currency: code}, %Localize.Number.Format.Options{}) do
    {:error,
     {Money.FormatError,
      "The options struct must be validated with currency: #{inspect(code)} to format this money"}}
  end

  def to_string(%Money{}, options) do
    {:error, invalid_options_error(options)}
  end

  def to_string(money, _options) do
    {:error, invalid_error(:not_money, "format", money)}
  end

  # Custom and private currencies are registered at runtime in
  # `Money.Currency.Store` and are unknown to `Localize.Currency`. When
  # formatting one, pass the `Localize.Currency` struct directly so the
  # number formatter uses it as-is rather than trying (and failing) to
  # resolve the code through `Localize.Currency`. ISO 4217 codes are left
  # as atoms so the formatter performs its normal locale-aware resolution.
  defp currency_for_format(currency) when is_atom(currency) and not is_nil(currency) do
    case Money.Currency.Store.get(currency) do
      %Localize.Currency{} = custom_currency -> custom_currency
      nil -> currency
    end
  end

  defp currency_for_format(currency) do
    currency
  end

  defp maybe_no_fractional_digits(options, money) do
    if integer?(money) && options[:no_fraction_if_integer] do
      Keyword.put(options, :fractional_digits, 0)
    else
      options
    end
  end

  defp translate_format_option(options) when is_list(options) do
    case Keyword.get(options, :format) do
      :long -> Keyword.put(options, :format, :currency_long)
      _ -> options
    end
  end

  defp normalize_filter([:all]), do: :all
  defp normalize_filter([filter]) when is_atom(filter), do: filter
  defp normalize_filter([]), do: nil
  defp normalize_filter(filter), do: filter

  @doc """
  Returns a formatted string representation of a `t:Money.t/0` or raises if
  there is an error.

  Formatting is performed according to the rules defined by CLDR. See
  `Localize.Number.to_string/2` for formatting options.  The default is to format
  as a currency which applies the appropriate rounding and fractional digits
  for the currency.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  * `options` is a keyword list, or a `t:Localize.Number.Format.Options.t/0`
    struct returned by `Localize.Number.Format.Options.validate_options/2`
    with `currency:` set to the currency of `money`. A struct for any other
    currency returns an error.

  ### Options

  * Any other options are passed to `Localize.Number.to_string/2`.

  ### Returns

  * a formatted string, or

  * raises an exception if the money cannot be formatted (for example
    when an option such as `:locale` or `:format` is invalid).

  ### Examples

      iex> Money.to_string! Money.new(:USD, 1234)
      "$1,234.00"

      iex> Money.to_string! Money.new(:JPY, 1234)
      "¥1,234"

      iex> Money.to_string! Money.new(:THB, 1234)
      "THB 1,234.00"

      iex> Money.to_string! Money.new(:USD, 1234), format: :long
      "1,234.00 US dollars"

  """
  @spec to_string!(Money.t(), Keyword.t() | Localize.Number.Format.Options.t()) ::
          String.t() | no_return()

  def to_string!(%Money{} = money, options \\ []) do
    case to_string(money, options) do
      {:ok, string} -> string
      {:error, %{__exception__: true} = exception} -> raise exception
      {:error, {exception, reason}} -> raise exception, reason
    end
  end

  @doc """
  Returns a formatted string representation of a range of money, such as a
  price range, in which the two amounts share the currency symbol.

  The amounts are joined by the range pattern CLDR defines for the locale.
  The symbol is kept where the locale writes it, before the first amount
  ("$20.00–40.00") or after the second ("20,00–40,00 €").

  ### Arguments

  * `money_start` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  * `money_end` is any valid `t:Money.t/0` type of the same currency as
    `money_start`. The two are formatted in the order given.

  * `options` is a keyword list of options.

  ### Options

  * `:approximate` is a boolean which, if `true`, formats the range with the
    locale's pattern for an approximate number ("~$20.00–40.00"). The default
    is `false`.

  * `:no_fraction_if_integer` is a boolean which, if `true`, will set
    `:fractional_digits` to `0` if both amounts are integer values.

  * Any other options are those of `Money.to_string/2`, except `:wrapper`,
    which returns an error, and formats that spell out a number, such as
    `:spellout`. The options, and any format options of `money_start`, apply
    to both amounts.

  ### Returns

  * `{:ok, string}` or

  * `{:error, reason}`.

  ### Notes

  * Two amounts that are formatted the same way, because they are equal or
    because they round to the same amount, are formatted once with the
    locale's pattern for an approximate number ("~$20.00").

  * Both amounts keep the symbol when either is negative or is formatted with
    a sign ("-$20.00–$40.00"), since a shared symbol would leave it unclear
    whether the sign applies to one amount or to both.

  ### Examples

      iex> Money.to_range_string(Money.new(:USD, 20), Money.new(:USD, 40))
      {:ok, "$20.00–40.00"}

      iex> Money.to_range_string(Money.new(:USD, 20), Money.new(:USD, 40), no_fraction_if_integer: true)
      {:ok, "$20–40"}

      iex> Money.to_range_string(Money.new(:EUR, 20), Money.new(:EUR, 40), locale: "de")
      {:ok, "20,00–40,00\u00A0€"}

      iex> Money.to_range_string(Money.new(:USD, 20), Money.new(:USD, 40), format: :long)
      {:ok, "20.00–40.00 US dollars"}

      iex> Money.to_range_string(Money.new(:USD, 20), Money.new(:USD, 20))
      {:ok, "~$20.00"}

      iex> Money.to_range_string(Money.new(:USD, 20), Money.new(:EUR, 40))
      {:error,
       {ArgumentError,
        "Cannot format a range of monies with different currencies. Received :USD and :EUR."}}

  """
  @spec to_range_string(Money.t(), Money.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, {module(), String.t()}} | {:error, Exception.t()}

  def to_range_string(money_start, money_end, options \\ [])

  def to_range_string(%Money{currency: code_a}, %Money{currency: code_b}, _options)
      when code_a != code_b do
    {:error,
     {ArgumentError,
      "Cannot format a range of monies with different currencies. " <>
        "Received #{inspect(code_a)} and #{inspect(code_b)}."}}
  end

  def to_range_string(%Money{} = money_start, %Money{} = money_end, options) do
    with :ok <- check_range_amount(money_start),
         :ok <- check_range_amount(money_end),
         {:ok, {approximate, options}} <- range_options(money_start, money_end, options),
         {:ok, patterns} <- range_patterns(options[:locale]),
         {:ok, start_parts} <- money_parts(money_start, options),
         {:ok, end_parts} <- money_parts(money_end, options) do
      {:ok, format_range(start_parts, end_parts, approximate, patterns)}
    end
  end

  def to_range_string(%Money{}, money_end, _options) do
    {:error, invalid_error(:not_money, "format", money_end)}
  end

  def to_range_string(money_start, _money_end, _options) do
    {:error, invalid_error(:not_money, "format", money_start)}
  end

  # NaN is formatted without its currency, which a range would then lose.
  defp check_range_amount(%Money{amount: %Decimal{coef: coef}})
       when is_integer(coef) or coef == :inf do
    :ok
  end

  defp check_range_amount(%Money{amount: amount}) do
    {:error, invalid_amount_error(amount)}
  end

  defp range_options(money_start, money_end, options) do
    with {:ok, options} <- merge_range_options(money_start, options),
         {:ok, locale} <- validate_locale_option(options) do
      {approximate, options} =
        options
        |> Keyword.put(:locale, locale || Localize.get_locale())
        |> maybe_no_fractional_digits(money_start, money_end)
        |> translate_format_option()
        |> Keyword.pop(:approximate, false)

      {:ok, {approximate, options}}
    end
  end

  defp merge_range_options(%Money{currency: currency, format_options: format_options}, options) do
    case Enum.reject([options, format_options], &Keyword.keyword?/1) do
      [] ->
        [currency: currency_for_format(currency)]
        |> Keyword.merge(format_options)
        |> Keyword.merge(options)
        |> check_range_options()

      [invalid | _rest] ->
        {:error, invalid_options_error(invalid)}
    end
  end

  # `Localize.Number.to_parts/2` ignores a `:wrapper`.
  defp check_range_options(options) do
    cond do
      not is_boolean(Keyword.get(options, :approximate, false)) ->
        {:error,
         {ArgumentError,
          "The :approximate option must be a boolean. Found #{inspect(options[:approximate])}"}}

      not is_nil(options[:wrapper]) ->
        {:error, {ArgumentError, "The :wrapper option is not supported when formatting a range"}}

      true ->
        {:ok, options}
    end
  end

  defp maybe_no_fractional_digits(options, money_start, money_end) do
    if integer?(money_start) and integer?(money_end) do
      maybe_no_fractional_digits(options, money_start)
    else
      options
    end
  end

  defp range_patterns(locale) do
    with {:ok, number_system} <- Localize.Number.System.number_system_from_locale(locale) do
      Localize.Number.Format.misc_patterns_for(locale, number_system)
    end
  end

  # The formatted money as typed parts, so that the currency can be told from
  # the number. A digital token is formatted as `to_string/2` does.
  defp money_parts(%Money{currency: {:token, _token_id}}, _options) do
    {:error, token_format_error()}
  end

  defp money_parts(%Money{currency: token_id, amount: amount}, _options)
       when is_digital_token(token_id) do
    {:ok,
     [
       %{type: sign_type(amount), value: ""},
       %{type: :currency, value: digital_token_symbol(token_id)},
       %{type: :integer, value: Decimal.to_string(amount, :normal)}
     ]}
  end

  # A negative amount has no minus sign in an accounting format, so it is
  # marked by an empty one.
  defp money_parts(%Money{amount: amount}, options) do
    with {:ok, parts} <- Localize.Number.to_parts(amount, options) do
      {:ok, [%{type: sign_type(amount), value: ""} | parts]}
    end
  end

  defp token_format_error do
    {Money.FormatError, "Formatting of digital tokens is not currently supported"}
  end

  defp sign_type(%Decimal{sign: -1}) do
    :minus_sign
  end

  defp sign_type(_amount) do
    :literal
  end

  defp format_range(start_parts, end_parts, approximate, patterns) do
    formatted_start = parts_to_string(start_parts)

    if formatted_start == parts_to_string(end_parts) do
      substitute([formatted_start], patterns.approximately)
    else
      {start_parts, end_parts} = share_currency(start_parts, end_parts)
      range = [parts_to_string(start_parts), parts_to_string(end_parts)]
      formatted_range = substitute(range, patterns.range)

      if approximate do
        substitute([formatted_range], patterns.approximately)
      else
        formatted_range
      end
    end
  end

  defp substitute(strings, pattern) do
    strings
    |> Localize.Substitution.substitute(pattern)
    |> IO.iodata_to_binary()
  end

  defp parts_to_string(parts) do
    Enum.map_join(parts, & &1.value)
  end

  # A currency before the numbers is kept on the first only, and one after
  # them on the second only.
  defp share_currency(start_parts, end_parts) do
    if Enum.any?(start_parts ++ end_parts, &(&1.type in [:minus_sign, :plus_sign])) do
      {start_parts, end_parts}
    else
      {drop_trailing_currency(start_parts), drop_leading_currency(end_parts)}
    end
  end

  defp drop_leading_currency(parts) do
    drop_currency(parts, &String.trim_leading/1)
  end

  defp drop_trailing_currency(parts) do
    parts
    |> Enum.reverse()
    |> drop_currency(&String.trim_trailing/1)
    |> Enum.reverse()
  end

  # With other text beside the currency, as in "20 (USD)", the currency stays.
  defp drop_currency(parts, trim) do
    {affix, number} = Enum.split_while(parts, &(&1.type in [:currency, :literal]))
    literals = Enum.reject(affix, &(&1.type == :currency))

    if literals != affix and Enum.all?(literals, &spacing?(&1.value)) do
      Enum.map(literals, &drop_spaces/1) ++ trim_compact(number, trim)
    else
      parts
    end
  end

  # The space between the currency and the number goes with the currency, and
  # marks of the text's direction stay, since they place the number.
  defp drop_spaces(%{value: value} = part) do
    %{part | value: String.replace(value, ~r/\s/u, "")}
  end

  # The space beside a compact number's unit, as in "2 Mio. €", is part of
  # the unit rather than a literal.
  defp trim_compact([%{type: :compact, value: value} = part | rest], trim) do
    [%{part | value: trim.(value)} | rest]
  end

  defp trim_compact(parts, _trim) do
    parts
  end

  # Only spaces and the marks U+200E, U+200F and U+061C.
  defp spacing?(string) do
    string =~ ~r/^[\s\x{200E}\x{200F}\x{061C}]*$/u
  end

  @doc """
  Returns a formatted string representation of a range of money or raises if
  there is an error.

  ### Arguments

  * `money_start` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  * `money_end` is any valid `t:Money.t/0` type of the same currency as
    `money_start`.

  * `options` is a keyword list of options.

  ### Options

  See `Money.to_range_string/3`.

  ### Returns

  * a formatted string, or

  * raises an exception if the range cannot be formatted.

  ### Examples

      iex> Money.to_range_string!(Money.new(:USD, 20), Money.new(:USD, 40))
      "$20.00–40.00"

      iex> Money.to_range_string!(Money.new(:USD, 20), Money.new(:USD, 40), approximate: true)
      "~$20.00–40.00"

  """
  @spec to_range_string!(Money.t(), Money.t(), Keyword.t()) :: String.t() | no_return()
  def to_range_string!(money_start, money_end, options \\ []) do
    case to_range_string(money_start, money_end, options) do
      {:ok, string} -> string
      {:error, %{__exception__: true} = exception} -> raise exception
      {:error, {exception, reason}} -> raise exception, reason
    end
  end

  @doc """
  Returns the amount part of a `Money` type as a `Decimal`.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  ### Returns

  * a `Decimal.t`, or

  * `{:error, {Money.Invalid, message}}` if `money` is not a money.

  ### Examples

      iex> m = Money.new("USD", 100)
      iex> Money.to_decimal(m)
      Decimal.new(100)

  """
  @spec to_decimal(money :: Money.t()) :: Decimal.t() | {:error, {module(), String.t()}}
  def to_decimal(%Money{amount: amount}) do
    amount
  end

  def to_decimal(money) do
    {:error, invalid_error(:not_money, "take the amount of", money)}
  end

  @doc """
  Returns the currecny code of a `Money` type
  as an `atom`.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  ### Returns

  * the currency code as an `t:atom`, or

  * `{:error, {Money.Invalid, message}}` if `money` is not a money.

  ### Examples

      iex> m = Money.new("USD", 100)
      iex> Money.to_currency_code(m)
      :USD

  """
  @doc since: "5.6.0"
  @spec to_currency_code(money :: Money.t()) :: atom() | {:error, {module(), String.t()}}
  def to_currency_code(%Money{currency: currency_code}) do
    currency_code
  end

  def to_currency_code(money) do
    {:error, invalid_error(:not_money, "take the currency code of", money)}
  end

  @doc """
  The absolute value of a `t:Money.t/0` amount.
  Returns a `t:Money.t/0` type with a positive sign for the amount.

  The result is exact, whatever the precision of the amount, and does
  not depend on the caller's `Decimal.Context`.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  ### Returns

  * a `t:Money.t/0`, or

  * `{:error, {exception, message}}` if `money` is not a money or its
    amount is not a `t:Decimal.t/0`.

  ### Examples

      iex> m = Money.new("USD", -100)
      iex> Money.abs(m)
      Money.new(:USD, "100")

  """
  @spec abs(money :: Money.t()) :: Money.t() | {:error, {module(), String.t()}}
  def abs(money) do
    case Money.Arithmetic.abs_money(money) do
      {:ok, absolute} -> absolute
      {:error, reason} -> {:error, invalid_error(reason, "take the absolute value of", money)}
    end
  end

  @doc """
  Add two `Money` values.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`.

  The result is exact, whatever the precision of the amounts, and does
  not depend on the caller's `Decimal.Context`.

  ### Returns

  * `{:ok, money}`, or

  * `{:error, {exception, message}}` if the currencies differ, an
    argument is not a `t:Money.t/0` with a `Decimal` amount, an
    exponent of the result is outside -6176 to 6144, or `Decimal.add/2`
    cannot add infinite amounts (±Infinity plus ∓Infinity).

  ### Examples

      iex> Money.add Money.new(:USD, 200), Money.new(:USD, 100)
      {:ok, Money.new(:USD, 300)}

      iex> Money.add Money.new(:USD, 200), Money.new(:AUD, 100)
      {:error, {ArgumentError, "Cannot add monies with different currencies. " <>
        "Received :USD and :AUD."}}

  """
  @spec add(money_1 :: Money.t(), money_2 :: Money.t()) ::
          {:ok, Money.t()} | {:error, {module(), String.t()}}

  def add(money_a, money_b) do
    case Money.Arithmetic.add_money(money_a, money_b) do
      {:ok, sum} -> {:ok, sum}
      {:error, reason} -> money_error(:add, reason, money_a, money_b)
    end
  end

  @doc """
  Add two `t:Money.t/0` values or raise on error.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`.

  ### Returns

  * a `t:Money.t/0` struct or

  * raises an exception

  ### Examples

      iex> Money.add! Money.new(:USD, 200), Money.new(:USD, 100)
      Money.new(:USD, "300")

      Money.add! Money.new(:USD, 200), Money.new(:CAD, 500)
      ** (ArgumentError) Cannot add two %Money{} with different currencies. Received :USD and :CAD.

  """
  @spec add!(money_1 :: Money.t(), money_2 :: Money.t()) :: t() | no_return()

  def add!(money_1, money_2) do
    case add(money_1, money_2) do
      {:ok, result} -> result
      {:error, {exception, message}} -> raise exception, message
    end
  end

  @doc """
  Subtract one `t:Money.t/0` value struct from another.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`.

  The result is exact, whatever the precision of the amounts, and does
  not depend on the caller's `Decimal.Context`.

  ### Returns

  * `{:ok, money}`, or

  * `{:error, {exception, message}}` if the currencies differ, an
    argument is not a `t:Money.t/0` with a `Decimal` amount, an
    exponent of the result is outside -6176 to 6144, or `Decimal.sub/2`
    cannot subtract infinite amounts (±Infinity less ±Infinity).

  ### Examples

      iex> Money.sub Money.new(:USD, 200), Money.new(:USD, 100)
      {:ok, Money.new(:USD, 100)}

  """
  @spec sub(money_1 :: Money.t(), money_2 :: Money.t()) ::
          {:ok, Money.t()} | {:error, {module(), String.t()}}

  def sub(money_a, money_b) do
    case Money.Arithmetic.sub_money(money_a, money_b) do
      {:ok, difference} -> {:ok, difference}
      {:error, reason} -> money_error(:sub, reason, money_a, money_b)
    end
  end

  # `Money.Arithmetic.add_money/2` and `sub_money/2` check the currencies
  # and return their errors as data: here they become messages, and an
  # amount that is NaN or infinite is added or subtracted with Decimal.
  defp money_error(operation, :special_amount, money_a, %Money{} = money_b) do
    decimal = decimal_operation(operation)

    with {:ok, result} <-
           decimal_result(fn -> decimal.(money_a.amount, money_b.amount) end, monies(operation)) do
      {:ok, %{money_b | amount: result}}
    end
  end

  defp money_error(:add, {:different_currencies, code_a, code_b}, _money_a, _money_b) do
    {:error,
     {ArgumentError,
      "Cannot add monies with different currencies. " <>
        "Received #{inspect(code_a)} and #{inspect(code_b)}."}}
  end

  defp money_error(:sub, {:different_currencies, code_a, code_b}, _money_a, _money_b) do
    {:error,
     {ArgumentError,
      "Cannot subtract two monies with different currencies. " <>
        "Received #{inspect(code_a)} and #{inspect(code_b)}."}}
  end

  defp money_error(operation, :invalid_amount, money_a, money_b) do
    {:error,
     {Money.InvalidAmountError,
      "Cannot #{verb(operation)} amount #{inspect(invalid_amount(money_a, money_b))}"}}
  end

  defp money_error(:add, :not_money, money_a, money_b) do
    {:error, {Money.Invalid, "Cannot add #{inspect(money_a)} and #{inspect(money_b)}"}}
  end

  defp money_error(:sub, :not_money, money_a, money_b) do
    {:error, {Money.Invalid, "Cannot subtract #{inspect(money_b)} from #{inspect(money_a)}"}}
  end

  defp money_error(operation, reason, _money_a, _money_b) do
    {:error, {ArgumentError, "#{monies(operation)}: #{arithmetic_reason(reason)}"}}
  end

  defp decimal_operation(:add) do
    &Decimal.add/2
  end

  defp decimal_operation(:sub) do
    &Decimal.sub/2
  end

  defp verb(:add) do
    "add"
  end

  defp verb(:sub) do
    "subtract"
  end

  defp monies(operation) do
    "Cannot #{verb(operation)} monies"
  end

  @doc """
  Subtract one `Money` value struct from another and raise on error.

  Returns either `{:ok, money}` or `{:error, reason}`.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`.

  ### Returns

  * a `t:Money.t/0` struct or

  * raises an exception.

  ### Examples

      iex> Money.sub! Money.new(:USD, 200), Money.new(:USD, 100)
      Money.new(:USD, "100")

      Money.sub! Money.new(:USD, 200), Money.new(:CAD, 500)
      ** (ArgumentError) Cannot subtract monies with different currencies. Received :USD and :CAD.

  """
  @spec sub!(money_1 :: Money.t(), money_2 :: Money.t()) :: Money.t() | none()

  def sub!(a, b) do
    case sub(a, b) do
      {:ok, result} -> result
      {:error, {exception, message}} -> raise exception, message
    end
  end

  @doc """
  Multiply a `Money` value by a number.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  * `number` is an integer, float or `t:Decimal.t/0`.

  > Note that multipling one `t:Money.t/0` by another is not supported.

  The result is exact, whatever the precision of the amounts, and does
  not depend on the caller's `Decimal.Context`.

  ### Returns

  * `{:ok, money}`, or

  * `{:error, {exception, message}}` if `number` is not a number,
    `money` is not a `t:Money.t/0` with a `Decimal` amount, the
    exponent of the product is outside -6176 to 6144, or
    `Decimal.mult/2` cannot multiply an infinite amount (±Infinity by
    zero).

  ### Examples

      iex> Money.mult(Money.new(:USD, 200), 2)
      {:ok, Money.new(:USD, 400)}

      iex> Money.mult(Money.new(:USD, 200), "xx")
      {:error, {ArgumentError, "Cannot multiply money by \\"xx\\""}}

  """
  @spec mult(Money.t(), multiplier()) ::
          {:ok, Money.t()} | {:error, {module(), String.t()}}

  def mult(%Money{amount: %Decimal{}} = money, number) when is_integer(number) do
    multiply(money, Decimal.new(number), number)
  end

  def mult(%Money{amount: %Decimal{}} = money, number) when is_float(number) do
    multiply(money, Decimal.from_float(number), number)
  end

  def mult(%Money{amount: %Decimal{}} = money, %Decimal{} = number) do
    multiply(money, number, number)
  end

  def mult(%Money{amount: %Decimal{}}, other) do
    {:error, {ArgumentError, "Cannot multiply money by #{inspect(other)}"}}
  end

  def mult(%Money{amount: amount}, _number) do
    {:error, {Money.InvalidAmountError, "Cannot multiply amount #{inspect(amount)}"}}
  end

  def mult(other, _number) do
    {:error, {Money.Invalid, "Cannot multiply #{inspect(other)}"}}
  end

  defp multiply(%Money{amount: amount} = money, multiplier, number) do
    description = "Cannot multiply money by #{inspect(number)}"

    with {:ok, product} <-
           calculate(&Money.Arithmetic.mult/2, &Decimal.mult/2, amount, multiplier, description) do
      {:ok, %{money | amount: product}}
    end
  end

  @doc """
  Multiply a `Money` value by a number and raise on error.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`.

  * `number` is an integer, float or `t:Decimal.t/0`.

  ### Returns

  * a `t:Money.t/0` or

  * raises an exception

  ### Examples

      iex> Money.mult!(Money.new(:USD, 200), 2)
      Money.new(:USD, "400")

      Money.mult!(Money.new(:USD, 200), :invalid)
      ** (ArgumentError) Cannot multiply money by :invalid

  """
  @spec mult!(Money.t(), multiplier()) :: Money.t() | none()

  def mult!(money, number) do
    case mult(money, number) do
      {:ok, result} -> result
      {:error, {exception, message}} -> raise exception, message
    end
  end

  @doc """
  Divide a `Money` value by a number.

  ### Arguments

  * `money` is any valid `t:Money.t/0` types returned
    by `Money.new/2`

  * `number` is an integer, float or `Decimal.t`

  > Note that dividing one %Money{} by another is not supported.

  The quotient is rounded to 34 significant digits with banker's
  rounding (`:half_even`), and does not depend on the caller's
  `Decimal.Context`. An exact quotient of 34 digits or fewer is
  returned exactly.

  ### Returns

  * `{:ok, money}`, or

  * `{:error, {exception, message}}` if `number` is zero or not a
    number, `money` is not a `t:Money.t/0` with a `Decimal` amount,
    the exponent of the quotient is outside -6176 to 6144, or
    `Decimal.div/2` cannot divide an infinite amount (±Infinity by
    ±Infinity).

  ### Examples

      iex> Money.div Money.new(:USD, 200), 2
      {:ok, Money.new(:USD, 100)}

      iex> Money.div(Money.new(:USD, 200), 0)
      {:error, {ArgumentError, "Cannot divide money by zero"}}

      iex> Money.div(Money.new(:USD, 200), "xx")
      {:error, {ArgumentError, "Cannot divide money by \\"xx\\""}}

  """
  @spec div(Money.t(), multiplier()) ::
          {:ok, Money.t()} | {:error, {module(), String.t()}}

  def div(%Money{amount: %Decimal{}} = money, number) when is_integer(number) do
    divide(money, Decimal.new(number), number)
  end

  def div(%Money{amount: %Decimal{}} = money, number) when is_float(number) do
    divide(money, Decimal.from_float(number), number)
  end

  def div(%Money{amount: %Decimal{}} = money, %Decimal{} = number) do
    divide(money, number, number)
  end

  def div(%Money{amount: %Decimal{}}, other) do
    {:error, {ArgumentError, "Cannot divide money by #{inspect(other)}"}}
  end

  def div(%Money{amount: amount}, _number) do
    {:error, {Money.InvalidAmountError, "Cannot divide amount #{inspect(amount)}"}}
  end

  def div(other, _number) do
    {:error, {Money.Invalid, "Cannot divide #{inspect(other)}"}}
  end

  defp divide(_money, %Decimal{coef: 0}, _number) do
    {:error, {ArgumentError, "Cannot divide money by zero"}}
  end

  defp divide(%Money{amount: amount} = money, divisor, number) do
    description = "Cannot divide money by #{inspect(number)}"

    with {:ok, quotient} <-
           calculate(&Money.Arithmetic.div/2, &Decimal.div/2, amount, divisor, description) do
      {:ok, %{money | amount: quotient}}
    end
  end

  # Finite decimals are calculated by `Money.Arithmetic`, which is exact
  # for `add`, `sub` and `mult`, rounds a quotient to 34 digits with
  # banker's rounding, and does not read the caller's `Decimal.Context`.
  # NaN, ±Infinity and values Decimal coerces (an integer exchange rate)
  # keep Decimal's own behaviour.
  defp calculate(
         exact,
         _decimal,
         %Decimal{coef: left_coef} = left,
         %Decimal{coef: right_coef} = right,
         description
       )
       when is_integer(left_coef) and is_integer(right_coef) do
    case exact.(left, right) do
      {:ok, result} -> {:ok, result}
      {:error, reason} -> {:error, {ArgumentError, "#{description}: #{arithmetic_reason(reason)}"}}
    end
  end

  defp calculate(_exact, decimal, left, right, description) do
    decimal_result(fn -> decimal.(left, right) end, description)
  end

  defp arithmetic_reason(:exponent_out_of_range) do
    "an exponent is outside the range -6176 to 6144"
  end

  defp arithmetic_reason(:division_by_zero) do
    "division by zero"
  end

  defp arithmetic_reason(:not_finite) do
    "an amount is not finite"
  end

  defp arithmetic_reason(:invalid_rate) do
    "an exchange rate is not a positive finite number"
  end

  # `Decimal.add/2`, `sub/2`, `mult/2` and `div/2` raise for an invalid
  # operation (such as ±Infinity less ±Infinity) and for any signal the
  # caller's `Decimal.Context` traps, and have no form that returns an
  # error instead.
  defp decimal_result(operation, description) do
    {:ok, operation.()}
  rescue
    error in Decimal.Error ->
      {:error, {ArgumentError, "#{description}: #{Exception.message(error)}"}}
  end

  # The first amount of two monies that is not a `Decimal`.
  defp invalid_amount(%Money{amount: %Decimal{}}, %Money{amount: amount}) do
    amount
  end

  defp invalid_amount(%Money{amount: amount}, _money) do
    amount
  end

  @doc """
  Divide a `Money` value by a number and raise on error.

  ### Arguments

  * `money` is any valid `t:Money.t/0` types returned
    by `Money.new/2`

  * `number` is an integer, float or `Decimal.t`

  ### Returns

  * a `t:Money.t/0` struct or

  * raises an exception

  ### Examples

      iex> Money.div!(Money.new(:USD, 200), 2)
      Money.new(:USD, "100")

      iex> Money.div!(Money.new(:USD, 200), "xx")
      ** (ArgumentError) Cannot divide money by "xx"

  """
  @spec div!(Money.t(), multiplier()) :: Money.t() | none()

  def div!(money, number) do
    case Money.div(money, number) do
      {:ok, result} -> result
      {:error, {exception, message}} -> raise exception, message
    end
  end

  @doc """
  Return the minimum of two `t:Money.t/0` amounts.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`. `money_1` and `money_2` should be of the same
    currency.

  ### Returns

  * `{:ok, minimum_money}` or

  * `{:error, reason}`

  ### Examples

      iex> Money.min(Money.new(:USD, 200), Money.new(:USD, 300))
      {:ok, Money.new(:USD, 200)}

      iex> Money.min(Money.new(:USD, 200), Money.new(:AUD, 200))
      {:error,
        {ArgumentError, "Cannot compare monies with different currencies. Received :USD and :AUD."}}

  """
  @doc since: "5.18.0"

  @spec min(money_1 :: Money.t(), money_2 :: Money.t()) ::
          {:ok, Money.t()} | {:error, {module(), String.t()}}

  def min(money_1, money_2) do
    case compare(money_1, money_2) do
      :gt -> {:ok, money_2}
      :eq -> {:ok, money_2}
      :lt -> {:ok, money_1}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Return the maximum of two `t:Money.t/0` amounts.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`. `money_1` and `money_2` should be of the same
    currency.

  ### Returns

  * `{:ok, maximum_money}` or

  * `{:error, reason}`.

  ### Examples

      iex> Money.max(Money.new(:USD, 200), Money.new(:USD, 300))
      {:ok, Money.new(:USD, 300)}

      iex> Money.max(Money.new(:USD, 200), Money.new(:AUD, 200))
      {:error,
        {ArgumentError, "Cannot compare monies with different currencies. Received :USD and :AUD."}}

  """
  @doc since: "5.18.0"

  @spec max(money_1 :: Money.t(), money_2 :: Money.t()) ::
          {:ok, Money.t()} | {:error, {module(), String.t()}}

  def max(money_1, money_2) do
    case compare(money_1, money_2) do
      :lt -> {:ok, money_2}
      :eq -> {:ok, money_2}
      :gt -> {:ok, money_1}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Return the minimum of two `t:Money.t/0` amounts or
  raises an exception.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`. `money_1` and `money_2` should be of the same
    currency.

  ### Returns

  * `minimum_money` or

  * raises an exception.

  ### Examples

      iex> Money.min!(Money.new(:USD, 200), Money.new(:USD, 300))
      Money.new(:USD, 200)

      iex> Money.min!(Money.new(:USD, 200), Money.new(:AUD, 200))
      ** (ArgumentError) Cannot compare monies with different currencies. Received :USD and :AUD.

  """
  @doc since: "5.18.0"

  @spec min!(money_1 :: Money.t(), money_2 :: Money.t()) ::
          Money.t() | no_return()

  def min!(money_1, money_2) do
    case compare(money_1, money_2) do
      :gt -> money_2
      :eq -> money_2
      :lt -> money_1
      {:error, {exception, reason}} -> raise exception, reason
    end
  end

  @doc """
  Return the maximum of two `t:Money.t/0` amounts or
  raises an exception.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`. `money_1` and `money_2` should be of the same
    currency.

  ### Returns

  * `maximum_money` or

  * raises an exception.

  ### Examples

      iex> Money.max!(Money.new(:USD, 200), Money.new(:USD, 300))
      Money.new(:USD, 300)

      iex> Money.max!(Money.new(:USD, 200), Money.new(:AUD, 200))
      ** (ArgumentError) Cannot compare monies with different currencies. Received :USD and :AUD.

  """
  @doc since: "5.18.0"

  @spec max!(money_1 :: Money.t(), money_2 :: Money.t()) ::
          Money.t() | no_return()

  def max!(money_1, money_2) do
    case compare(money_1, money_2) do
      :lt -> money_2
      :eq -> money_2
      :gt -> money_1
      {:error, {exception, reason}} -> raise exception, reason
    end
  end

  @doc """
  Clamps a `t:Money.t/0` to be in the range of `minimum`
  to `maximum`.

  ### Arguments

  * `money`, `minimum` and `maximum` are any valid `t:Money.t/0` types returned
    by `Money.new/2`. They should be of the same currency.

  ### Returns

  * `{:ok, money]` where `money` is clamped to the `minimum` or `maximum` if required.
      * If `money` is within the range `minimum..maximum` then `money` is returned unchanged.
      * If `money` is less than `minimum` then `minimum` is returned.
      * If `money` is greater than `maximum` then `maximum` is returned.

  * or `{:error, reason}`.

  ### Examples

      iex> Money.clamp(Money.new(:USD, 100), Money.new(:USD, 50), Money.new(:USD, 200))
      {:ok, Money.new(:USD, 100)}

      iex> Money.clamp(Money.new(:USD, 300), Money.new(:USD, 50), Money.new(:USD, 200))
      {:ok, Money.new(:USD, 200)}

      iex> Money.clamp(Money.new(:USD, 10), Money.new(:USD, 50), Money.new(:USD, 200))
      {:ok, Money.new(:USD, 50)}

      iex> Money.clamp(Money.new(:USD, 10), Money.new(:USD, 300), Money.new(:USD, 200))
      {:error,
        {ArgumentError,
          "Minimum must be less than maximum. Found Money.new(:USD, \\"300\\") and Money.new(:USD, \\"200\\")"}}

      iex> Money.clamp(Money.new(:USD, 10), Money.new(:AUD, 300), Money.new(:EUR, 200))
      {:error, {ArgumentError, "Cannot compare monies with different currencies. Received :USD, :AUD and :EUR"}}

  """
  @doc since: "5.18.0"

  @spec clamp(money :: Money.t(), minimum :: Money.t(), maximum :: Money.t()) ::
          {:ok, Money.t()} | {:error, {module(), String.t()}}

  def clamp(
        %__MODULE__{currency: same_currency} = money,
        %__MODULE__{currency: same_currency} = minimum,
        %__MODULE__{currency: same_currency} = maximum
      ) do
    case compare(minimum, maximum) do
      :lt -> clamp_between(money, minimum, maximum)
      {:error, reason} -> {:error, reason}
      _order -> {:error, {ArgumentError, minimum_message(minimum, maximum)}}
    end
  end

  def clamp(%Money{currency: code_a}, %Money{currency: code_b}, %Money{currency: code_c}) do
    {:error, compare_error(code_a, code_b, code_c)}
  end

  def clamp(money, minimum, maximum) do
    {:error,
     {Money.Invalid,
      "Cannot clamp #{inspect(money)} between #{inspect(minimum)} and #{inspect(maximum)}"}}
  end

  defp clamp_between(money, minimum, maximum) do
    with {:ok, upper} <- Money.min(maximum, money) do
      Money.max(minimum, upper)
    end
  end

  defp minimum_message(minimum, maximum) do
    "Minimum must be less than maximum. Found #{inspect(minimum)} and #{inspect(maximum)}"
  end

  @doc """
  Clamps a `t:Money.t/0` to be in the range of `minimum`
  to `maximum` or raises an exception.

  ### Arguments

  * `money`, `minimum` and `maximum` are any valid `t:Money.t/0` types returned
    by `Money.new/2`. They should be of the same currency.

  ### Returns

  * `money` where `money` is clamped to the `minimum` or `maximum` if required.
      * If `money` is within the range `minimum..maximum` then `money` is returned unchanged.
      * If `money` is less than `minimum` then `minimum` is returned.
      * If `money` is greater than `maximum` then `maximum` is returned.

  * or `{:error, reason}`.

  ### Examples

      iex> Money.clamp!(Money.new(:USD, 100), Money.new(:USD, 50), Money.new(:USD, 200))
      Money.new(:USD, 100)

      iex> Money.clamp!(Money.new(:USD, 300), Money.new(:USD, 50), Money.new(:USD, 200))
      Money.new(:USD, 200)

      iex> Money.clamp!(Money.new(:USD, 10), Money.new(:USD, 50), Money.new(:USD, 200))
      Money.new(:USD, 50)

      iex> Money.clamp!(Money.new(:USD, 10), Money.new(:USD, 300), Money.new(:USD, 200))
      ** (ArgumentError) Minimum must be less than maximum. Found Money.new(:USD, "300") and Money.new(:USD, "200")

      iex> Money.clamp!(Money.new(:USD, 10), Money.new(:AUD, 300), Money.new(:EUR, 200))
      ** (ArgumentError) Cannot compare monies with different currencies. Received :USD, :AUD and :EUR

  """
  @doc since: "5.18.0"

  @spec clamp!(money :: Money.t(), minimum :: Money.t(), maximum :: Money.t()) ::
          Money.t() | no_return()

  def clamp!(money, minimum, maximum) do
    case clamp(money, minimum, maximum) do
      {:ok, clamped} -> clamped
      {:error, {exception, reason}} -> raise exception, reason
    end
  end

  @doc """
  Returns a boolean indicating if the `t:Money.t/0` is in the
  range `minimum..maximum`.

  ### Arguments

  * `money`, `minimum` and `maximum` are any valid `t:Money.t/0` types returned
    by `Money.new/2`. They should be of the same currency.

  ### Returns

  * `true` or `false`, or

  * raises `ArgumentError` if an argument is not a money, the monies
    have different currencies, an amount cannot be compared or
    `minimum` is greater than `maximum`.

  ### Examples

      iex> Money.within?(Money.new(:USD, 100), Money.new(:USD, 50), Money.new(:USD, 200))
      true

      iex> Money.within?(Money.new(:USD, 10), Money.new(:USD, 50), Money.new(:USD, 200))
      false

      iex> Money.within?(Money.new(:USD, 10), Money.new(:USD, 50), Money.new(:USD, 50))
      false

      iex> Money.within?(Money.new(:USD, 50), Money.new(:USD, 50), Money.new(:USD, 50))
      true

      iex> Money.within?(Money.new(:USD, 100), Money.new(:USD, 300), Money.new(:USD, 200))
      ** (ArgumentError) Minimum must be less than maximum. Found Money.new(:USD, "300") and Money.new(:USD, "200")

      iex> Money.within?(Money.new(:USD, 10), Money.new(:AUD, 300), Money.new(:EUR, 200))
      ** (ArgumentError) Cannot compare monies with different currencies. Received :USD, :AUD and :EUR

  """
  @doc since: "5.18.0"

  @spec within?(money :: Money.t(), minimum :: Money.t(), maximum :: Money.t()) :: boolean()

  def within?(
        %__MODULE__{currency: same_currency} = money,
        %__MODULE__{currency: same_currency} = minimum,
        %__MODULE__{currency: same_currency} = maximum
      ) do
    bounds = compare(minimum, maximum)
    lower = compare(money, minimum)
    upper = compare(money, maximum)
    within_bounds(bounds, lower, upper, {minimum, maximum})
  end

  def within?(%Money{currency: code_a}, %Money{currency: code_b}, %Money{currency: code_c}) do
    {_exception, reason} = compare_error(code_a, code_b, code_c)
    raise ArgumentError, reason
  end

  def within?(money, minimum, maximum) do
    raise ArgumentError,
          "Money.within?/3 expects three monies. Found #{inspect(money)}, " <>
            "#{inspect(minimum)} and #{inspect(maximum)}"
  end

  # A comparison that returns an error raises it as an `ArgumentError`,
  # as a predicate given what it cannot answer for.
  defp within_bounds({:error, {_exception, reason}}, _lower, _upper, _bounds) do
    raise ArgumentError, reason
  end

  defp within_bounds(_order, {:error, {_exception, reason}}, _upper, _bounds) do
    raise ArgumentError, reason
  end

  defp within_bounds(_order, _lower, {:error, {_exception, reason}}, _bounds) do
    raise ArgumentError, reason
  end

  defp within_bounds(:gt, _lower, _upper, {minimum, maximum}) do
    raise ArgumentError, minimum_message(minimum, maximum)
  end

  defp within_bounds(_order, lower, upper, _bounds) do
    lower in [:gt, :eq] and upper in [:lt, :eq]
  end

  @doc """
  Negate a `t:Money.t/0` value.

  ### Arguments

  * `money_1` is any valid `t:Money.t/0` type.

  The result is exact, whatever the precision of the amount, and does
  not depend on the caller's `Decimal.Context`. A zero amount is
  positive.

  ### Returns

  * `{:ok, negated_money}` with the amount negated, or

  * `{:error, {exception, message}}` if `money` is not a money or its
    amount is not a `t:Decimal.t/0`.

  ### Examples

      iex> Money.negate(Money.new(:USD, 200))
      {:ok, Money.new(:USD, -200)}

      iex> Money.negate(Money.new(:USD, -200))
      {:ok, Money.new(:USD, 200)}

  """
  @doc since: "5.18.0"

  @spec negate(money :: Money.t()) :: {:ok, Money.t()} | {:error, {module(), String.t()}}

  def negate(money) do
    case Money.Arithmetic.negate_money(money) do
      {:ok, negated} -> {:ok, negated}
      {:error, reason} -> {:error, invalid_error(reason, "negate", money)}
    end
  end

  defp invalid_error(:invalid_amount, action, %Money{amount: amount}) do
    {Money.InvalidAmountError, "Cannot #{action} amount #{inspect(amount)}"}
  end

  defp invalid_error(_reason, action, money) do
    {Money.Invalid, "Cannot #{action} #{inspect(money)}"}
  end

  @doc """
  Negate a `t:Money.t/0` value or raises an
  exception.

  ### Arguments

  * `money_1` is any valid `t:Money.t/0` type.

  ### Returns

  * `negated_money` with the amount negated or

  * raises an exception.

  ### Examples

      iex> Money.negate!(Money.new(:USD, 200))
      Money.new(:USD, -200)

      iex> Money.negate!(Money.new(:USD, -200))
      Money.new(:USD, 200)

  """
  @doc since: "5.18.0"

  @spec negate!(money :: Money.t()) :: Money.t() | no_return()

  def negate!(money) do
    case negate(money) do
      {:ok, negated} -> negated
      {:error, {exception, message}} -> raise exception, message
    end
  end

  @doc """
  Returns a boolean indicating if two `Money` values are equal

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`

  ### Returns

  * `true` if both monies have the same currency and equal amounts,
    otherwise `false`, or

  * raises `ArgumentError` if either is not a money with a
    `t:Decimal.t/0` amount.

  ### Examples

      iex> Money.equal?(Money.new(:USD, 200), Money.new(:USD, 200))
      true

      iex> Money.equal?(Money.new(:USD, 200), Money.new(:USD, 100))
      false

  """
  @spec equal?(money_1 :: Money.t(), money_2 :: Money.t()) :: boolean

  def equal?(money_1, money_2) do
    amount_1 = predicate_amount(money_1, "equal?/2")
    amount_2 = predicate_amount(money_2, "equal?/2")

    if money_1.currency == money_2.currency do
      Decimal.equal?(amount_1, amount_2)
    else
      false
    end
  end

  @doc """
  Sum a list of monies that may be in different
  currencies.

  ### Arguments

  * `money_list` is a list of any valid `t:Money.t/0` types returned
    by `Money.new/2`.

  * `rates` is a map of exchange rates. `sum/1` and `sum!/1` use the
    rates returned by `Money.ExchangeRates.latest_rates/0`, or `%{}` if
    the exchange rates retriever is not running. They only look up
    rates when `money_list` holds more than one currency.

  ### Returns

  * `{:ok, money}` where `money` is a `t:Money.t/0` representing the
    sum of the maybe converted money amounts. The currency of the sum is
    the currency of the first `Money` in the `money_list`.

  * `{:error, {exception, reason}}` describing an error.

  ### Examples

      iex> Money.sum([Money.new(:USD, 100), Money.new(:USD, 200), Money.new(:USD, 50)])
      {:ok, Money.new(:USD, 350)}

      iex> Money.sum([Money.new(:USD, 100), Money.new(:USD, 200), Money.new(:AUD, 50)], %{})
      {:error,
       {Money.ExchangeRateError, "No exchange rate is available for currency :AUD"}}

      iex> rates = %{AUD: Decimal.new(2), USD: Decimal.new(1)}
      iex> Money.sum [Money.new(:USD, 100), Money.new(:USD, 200), Money.new(:AUD, 50)], rates
      {:ok, Money.new(:USD, "325")}

  """
  @doc since: "5.3.0"
  @spec sum(
          [t(), ...],
          ExchangeRates.t() | {:ok, ExchangeRates.t()} | {:error, {module(), String.t()}}
        ) ::
          {:ok, t()} | {:error, {module(), String.t()}}

  def sum(money_list, {:ok, rates}) when is_map(rates) do
    sum(money_list, rates)
  end

  def sum(_money_list, {:error, reason}) do
    {:error, reason}
  end

  def sum([%Money{currency: target_currency} | _rest] = money_list, %{} = rates) do
    with {:ok, converted} <- convert_all(money_list, target_currency, rates, [], money_list) do
      sum_converted(converted)
    end
  end

  def sum(money_list, _rates) do
    {:error, {Money.Invalid, "Cannot sum #{inspect(money_list)}"}}
  end

  # Each money converted to the target currency; one already in it is
  # kept as it is, so a list in one currency needs no rates.
  defp convert_all([%Money{} = money | rest], target_currency, rates, converted, money_list) do
    with {:ok, money} <- to_currency(money, target_currency, rates) do
      convert_all(rest, target_currency, rates, [money | converted], money_list)
    end
  end

  defp convert_all([], _target_currency, _rates, converted, _money_list) do
    {:ok, Enum.reverse(converted)}
  end

  defp convert_all(_rest, _target_currency, _rates, _converted, money_list) do
    {:error, {Money.Invalid, "Cannot sum #{inspect(money_list)}"}}
  end

  # The monies are in one currency. `Money.Arithmetic.sum_money/1` adds
  # them exactly; when it refuses, adding them in turn with `add/2` sums
  # ±Infinity with Decimal and gives `add/2`'s error for the first pair
  # that cannot be added.
  defp sum_converted(monies) do
    case Money.Arithmetic.sum_money(monies) do
      {:ok, total} -> {:ok, total}
      {:error, _reason} -> add_in_turn(monies)
    end
  end

  defp add_in_turn([first | rest]) do
    Enum.reduce_while(rest, {:ok, first}, fn money, {:ok, total} ->
      case Money.add(total, money) do
        {:ok, total} -> {:cont, {:ok, total}}
        error -> {:halt, error}
      end
    end)
  end

  @doc """
  Sums a list of monies, converting any in another currency with the
  latest exchange rates. See `sum/2`.

  ### Arguments

  * `money_list` is a non-empty list of `t:Money.t/0`.

  ### Returns

  * `{:ok, money}` in the currency of the first money, or

  * `{:error, {exception, message}}` if the list is empty, holds a value
    that is not a money, or needs exchange rates that are not available.

  ### Example

      iex> Money.sum([Money.new(:USD, 100), Money.new(:USD, 50)])
      {:ok, Money.new(:USD, "150")}

  """
  @doc since: "5.3.0"
  @spec sum([t(), ...]) :: {:ok, t()} | {:error, {module(), String.t()}}
  def sum(money_list) do
    sum(money_list, default_rates(money_list))
  end

  @doc """
  Sum a list of monies that may be in different
  currencies or raise an exception on error.

  ### Arguments

  * `money_list` is a list of any valid `t:Money.t/0` types returned
    by `Money.new/2`.

  * `rates` is a map of exchange rates. `sum/1` and `sum!/1` use the
    rates returned by `Money.ExchangeRates.latest_rates/0`, or `%{}` if
    the exchange rates retriever is not running. They only look up
    rates when `money_list` holds more than one currency.

  ### Returns

  * A `t:Money.t/0`  representing the sum of the maybe
    converted money amounts. The currency of the sum is
    the currency of the first `Money` in the `money_list`.

  * raises an exception.

  ### Examples

      iex> Money.sum!([Money.new(:USD, 100), Money.new(:USD, 200), Money.new(:USD, 50)])
      Money.new(:USD, 350)

      iex> Money.sum!([Money.new(:USD, 100), Money.new(:USD, 200), Money.new(:AUD, 50)], %{})
      ** (Money.ExchangeRateError) No exchange rate is available for currency :AUD

      iex> rates = %{AUD: Decimal.new(2), USD: Decimal.new(1)}
      iex> Money.sum! [Money.new(:USD, 100), Money.new(:USD, 200), Money.new(:AUD, 50)], rates
      Money.new(:USD, "325")

  """
  @spec sum!(
          [t(), ...],
          ExchangeRates.t() | {:ok, ExchangeRates.t()} | {:error, {module(), String.t()}}
        ) ::
          t() | no_return()

  def sum!(money_list, rates) do
    case sum(money_list, rates) do
      {:ok, result} -> result
      {:error, {exception, message}} -> raise exception, message
    end
  end

  @doc """
  Sums a list of monies, converting any in another currency with the
  latest exchange rates, or raises an exception. See `sum!/2`.

  ### Arguments

  * `money_list` is a non-empty list of `t:Money.t/0`.

  ### Returns

  * a `t:Money.t/0` in the currency of the first money, or

  * raises an exception if the list is empty, holds a value that is not
    a money, or needs exchange rates that are not available.

  ### Example

      iex> Money.sum!([Money.new(:USD, 100), Money.new(:USD, 50)])
      Money.new(:USD, "150")

  """
  @doc since: "5.3.0"
  @spec sum!([t(), ...]) :: t() | no_return()
  def sum!(money_list) do
    sum!(money_list, default_rates(money_list))
  end

  # A list in one currency needs no conversion, so it skips the
  # exchange rates retriever.
  defp default_rates([%Money{currency: currency} | rest]) do
    if one_currency?(rest, currency) do
      %{}
    else
      case Money.ExchangeRates.latest_rates() do
        {:error, _} -> %{}
        {:ok, map} when is_map(map) -> map
      end
    end
  end

  defp default_rates(_money_list) do
    %{}
  end

  defp one_currency?([%Money{currency: currency} | rest], currency) do
    one_currency?(rest, currency)
  end

  defp one_currency?([], _currency) do
    true
  end

  defp one_currency?(_money_list, _currency) do
    false
  end

  @doc """
  Compares two `Money` values numerically. If the first number is greater
  than the second :gt is returned, if less than :lt is returned, if both
  numbers are equal :eq is returned.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`

  ### Returns

  *  `:gt` | `:eq` | `:lt` or

  * `{:error, {module(), String.t}}`

  ### Examples

      iex> Money.compare(Money.new(:USD, 200), Money.new(:USD, 100))
      :gt

      iex> Money.compare(Money.new(:USD, 200), Money.new(:USD, 200))
      :eq

      iex> Money.compare(Money.new(:USD, 200), Money.new(:USD, 500))
      :lt

      iex> Money.compare(Money.new(:USD, 200), Money.new(:CAD, 500))
      {:error,
       {ArgumentError,
        "Cannot compare monies with different currencies. Received :USD and :CAD."}}

  """
  @spec compare(money_1 :: Money.t(), money_2 :: Money.t()) ::
          :gt | :eq | :lt | {:error, {module(), String.t()}}

  def compare(money_1, money_2) do
    case Money.Arithmetic.compare_money(money_1, money_2) do
      {:ok, order} -> order
      {:error, reason} -> comparison_error(reason, money_1, money_2)
    end
  end

  # ±Infinity, and amounts whose exponents lie beyond Decimal's default
  # context, are compared by Decimal, which refuses NaN.
  defp comparison_error(reason, %Money{amount: amount_a}, %Money{amount: amount_b})
       when reason in [:special_amount, :exponent_out_of_range] do
    case decimal_result(fn -> Decimal.compare(amount_a, amount_b) end, "Cannot compare monies") do
      {:ok, order} -> order
      error -> error
    end
  end

  defp comparison_error({:different_currencies, code_a, code_b}, _money_1, _money_2) do
    {:error, compare_error(code_a, code_b)}
  end

  defp comparison_error(:invalid_amount, money_1, money_2) do
    {:error,
     {Money.InvalidAmountError,
      "Cannot compare amount #{inspect(invalid_amount(money_1, money_2))}"}}
  end

  defp comparison_error(:not_money, money_1, money_2) do
    {:error, {Money.Invalid, "Cannot compare #{inspect(money_1)} and #{inspect(money_2)}"}}
  end

  defp comparison_error(reason, _money_1, _money_2) do
    {:error, {ArgumentError, "Cannot compare monies: #{arithmetic_reason(reason)}"}}
  end

  defp compare_error(code_a, code_b) do
    {ArgumentError,
     "Cannot compare monies with different currencies. " <>
       "Received #{inspect(code_a)} and #{inspect(code_b)}."}
  end

  defp compare_error(code_a, code_b, code_c) do
    {ArgumentError,
     "Cannot compare monies with different currencies. " <>
       "Received #{inspect(code_a)}, #{inspect(code_b)} and #{inspect(code_c)}"}
  end

  @doc """
  Compares two `Money` values numerically and raises on error.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`.

  ### Returns

  *  `:gt` | `:eq` | `:lt` or

  * raises an exception

  ### Examples

      Money.compare! Money.new(:USD, 200), Money.new(:CAD, 500)
      ** (ArgumentError) Cannot compare monies with different currencies. Received :USD and :CAD.

  """
  @spec compare!(Money.t(), Money.t()) :: :lt | :eq | :gt | no_return()
  def compare!(money_1, money_2) do
    case compare(money_1, money_2) do
      {:error, {exception, reason}} -> raise exception, reason
      result -> result
    end
  end

  @doc """
  Compares two `Money` values numerically. If the first number is greater
  than the second #Integer<1> is returned, if less than Integer<-1> is
  returned. Otherwise, if both numbers are equal Integer<0> is returned.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`.

  ### Returns

  *  `-1` | `0` | `1` or

  * `{:error, {module(), String.t}}`

  ### Examples

      iex> Money.cmp Money.new(:USD, 200), Money.new(:USD, 100)
      1

      iex> Money.cmp Money.new(:USD, 200), Money.new(:USD, 200)
      0

      iex> Money.cmp Money.new(:USD, 200), Money.new(:USD, 500)
      -1

      iex> Money.cmp Money.new(:USD, 200), Money.new(:CAD, 500)
      {:error,
       {ArgumentError,
        "Cannot compare monies with different currencies. Received :USD and :CAD."}}

  """
  @spec cmp(money_1 :: Money.t(), money_2 :: Money.t()) ::
          -1 | 0 | 1 | {:error, {module(), String.t()}}
  def cmp(money_1, money_2) do
    case compare(money_1, money_2) do
      :lt -> -1
      :eq -> 0
      :gt -> 1
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Compares two `Money` values numerically and raises on error.

  ### Arguments

  * `money_1` and `money_2` are any valid `t:Money.t/0` types returned
    by `Money.new/2`

  ### Returns

  *  `-1` | `0` | `1` or

  * raises an exception

  ### Examples

      Money.cmp! Money.new(:USD, 200), Money.new(:CAD, 500)
      ** (ArgumentError) Cannot compare monies with different currencies. Received :USD and :CAD.

  """
  @spec cmp!(Money.t(), Money.t()) :: -1 | 0 | 1 | no_return()
  def cmp!(money_1, money_2) do
    case cmp(money_1, money_2) do
      {:error, {exception, reason}} -> raise exception, reason
      result -> result
    end
  end

  @doc """
  Split a `Money` value into a number of parts maintaining the currency's
  precision and rounding and ensuring that the parts sum to the original
  amount.

  ### Arguments

  * `money` is any `t:Money.t/0`.

  * `parts` is a positive integer number of parts into which the
    `money` is split.

  * `options` is a keyword list of options.

  ### Options

  * `:currency_digits` chooses the rounding unit, as for `Money.round/2`.

  * `:rounding_mode` is checked as for `Money.round/2` but does not
    change the result: the share is always truncated towards zero.

  ### Returns

  * `{split_amount, remainder}` where `split_amount` is the amount
    money allocated by the split and `remainder` is the amount
    left over that could not be allocated evenly, or

  * `{:error, {exception, message}}` if `parts` is not a positive
    integer, the money's currency cannot be resolved or an option
    is invalid.

  ### Notes

  Returns a tuple `{dividend, remainder}` as the function result
  derived as follows:

  1. Take the largest whole number of rounding units of the currency
    that `parts` shares of the money can hold: the exact quotient of
    the money and `parts`, truncated towards zero to the rounding unit,
    without forming the quotient, so an amount of any width is
    truncated once. A share rounded away from zero would leave a
    remainder of the other sign from the money, so no rounding mode
    applies. A digital token is not rounded: its share is the
    quotient.

  2. Return two numbers: the share and any remainder that could not be
    applied given the precision of the currency.

  So `split_amount` multiplied by `parts`, plus `remainder`, is exactly
  `money`, and the remainder has the money's sign and is less than one
  rounding unit of the currency for each part.

  ### Examples

      iex> Money.split(Money.new("123.5", :JPY), 3)
      {Money.new(:JPY, "41"), Money.new(:JPY, "0.5")}

      iex> Money.split(Money.new("123.4", :JPY), 3)
      {Money.new(:JPY, "41"), Money.new(:JPY, "0.4")}

      iex> Money.split(Money.new("123.7", :USD), 9)
      {Money.new(:USD, "13.74"), Money.new(:USD, "0.04")}

      iex> Money.split(Money.new(:USD, 200), 3)
      {Money.new(:USD, "66.66"), Money.new(:USD, "0.02")}

      iex> Money.split(Money.new(:USD, -200), 3)
      {Money.new(:USD, "-66.66"), Money.new(:USD, "-0.02")}

  """
  @spec split(money :: Money.t(), parts :: pos_integer(), options :: Keyword.t()) ::
          {Money.t(), Money.t()} | {:error, {module(), String.t()}}

  def split(money, parts, options \\ [])

  # Digital tokens are not rounded: the share is the quotient.
  def split(%Money{currency: token_id} = money, parts, _options)
      when is_digital_token(token_id) and is_integer(parts) and parts > 0 do
    with {:ok, share} <- Money.div(money, parts),
         {:ok, shares} <- mult(share, parts),
         {:ok, remainder} <- sub(money, shares) do
      {share, remainder}
    end
  end

  def split(%Money{} = money, parts, options) when is_integer(parts) and parts > 0 do
    if Keyword.keyword?(options) do
      split_money(money, parts, options)
    else
      {:error, invalid_options_error(options)}
    end
  end

  def split(%Money{}, parts, _options) do
    {:error, {ArgumentError, "Cannot split money into #{inspect(parts)} parts"}}
  end

  def split(money, _parts, _options) do
    {:error, invalid_error(:not_money, "split", money)}
  end

  # `Money.Rounding.split_decimal/4` truncates the exact quotient, so the
  # share is never rounded twice and the remainder takes the money's
  # sign. The rounding mode is checked, as for `round/2`, but not used.
  # Its errors are turned into messages as `round/2`'s are.
  defp split_money(%Money{currency: code, amount: amount}, parts, options) do
    with {:ok, {digits, increment, _rounding_mode}} <- rounding_terms(code, options) do
      case Money.Rounding.split_decimal(amount, parts, digits, increment) do
        {:ok, {share, remainder}} ->
          {%Money{currency: code, amount: share}, %Money{currency: code, amount: remainder}}

        {:error, reason} ->
          {:error, rounding_error(reason, amount)}
      end
    end
  end

  @doc """
  Proportionally spreads a given amount across the given portions with no remainder.

  ### Arguments

  * `amount` is any `t:Money.t/0`.

  * `portions` may be a non-empty list of `t:Money.t/0` in one currency,
    a non-empty list of numbers (integers, floats, `t:Decimal.t/0` or
    any mix of them), or a positive integer number of equal portions
    into which the `money` is spread. The portions must not sum to zero.

  * `options` is a keyword list of options, which will be applied to
    `Money.round/2`.

  Returns a list of `t:Money.t/0` that is the same length (or value of the integer),
  with the amount spread as evenly as the currency's smallest unit allows.
  The result is derived as follows:

  1. Round the amount as `Money.round/2` does with the same options.

  2. Calculate partial sums of the given portions.

  3. Starting with the last portion, calculate what the portions before it
     should receive, then subtract that from the amount still to spread and
     round the difference, as `Money.round/2` does, to give the portion's
     share. A difference that would give a portion of zero a share, or a
     portion a share of the opposite sign, gives a share of zero. The first
     portion receives what is left.

  For example, with `[2, 1]` as portions and `$1` to spread, 2/3 of the amount
  should remain after `1` receives its portion, so its share is `$1.00 - 0.6666…`
  rounded, `$0.33`, and `$1.00 - 0.33` is left for `2`. This approach avoids
  numerical instability by using the expected remaining amount, rather than
  summing up values as they are doled out.

  Everything is computed exactly, with integers, so an amount or a portion of
  any width is spread as evenly as one of a few digits. Number portions are
  read as decimals: a `t:Decimal.t/0` as it is, and a float as its shortest
  decimal form, so `0.1` is one tenth. A digital token is not rounded: its
  shares are the quotients to 34 significant digits, and the first share
  takes what is left.

  ### Options

  The options are those of `Money.round/2`.

  ### Returns

  * a list of `t:Money.t/0` whose sum equals the amount rounded as
    `Money.round/2` rounds it with the same options, or

  * `{:error, {exception, message}}` if `amount` is not a
    `t:Money.t/0`, the portions are invalid (a count below one, an
    empty list, a mix of numbers and monies, monies in more than one
    currency, portions that are not finite, or portions that sum to
    zero), the money cannot be rounded (its currency cannot be
    resolved or its amount is infinite), an option is invalid for
    `Money.round/2`, or an exponent of the amount or a portion is
    outside -6176 to 6144.

  ### Examples

      iex> Money.spread(Money.new(:usd, 10), [Money.new(:usd, 10), Money.new(:usd, 1)])
      [Money.new(:USD, "9.09"), Money.new(:USD, "0.91")]

      iex> Money.spread(Money.new(:usd, "2.50"), [2.5, 1, 1])
      [Money.new(:USD, "1.39"), Money.new(:USD, "0.55"), Money.new(:USD, "0.56")]

      iex> Money.spread(Money.new(:usd, "2.50"), [Decimal.new("2.5"), Decimal.new(1), 1])
      [Money.new(:USD, "1.39"), Money.new(:USD, "0.55"), Money.new(:USD, "0.56")]

      iex> Money.spread(Money.new(:usd, 2), 3)
      [Money.new(:USD, "0.67"), Money.new(:USD, "0.66"), Money.new(:USD, "0.67")]

      iex> Money.spread(Money.new(:dkk, "1.01"), 2, currency_digits: :cash)
      [Money.new(:DKK, "0.50"), Money.new(:DKK, "0.50")]

  """
  @spec spread(
          Money.t(),
          [Money.t(), ...] | [number() | Decimal.t(), ...] | pos_integer(),
          Keyword.t()
        ) ::
          list(Money.t()) | {:error, {module(), String.t()}}
  def spread(amount, portions, options \\ [])
  def spread([], _, _), do: []

  def spread(%Money{} = amount, portions, options) when is_integer(portions) and portions > 0 do
    spread(amount, List.duplicate(1, portions), options)
  end

  def spread(%Money{} = amount, [_ | _] = portions, options) do
    if Keyword.keyword?(options) do
      spread_money(amount, portions, options)
    else
      {:error, invalid_options_error(options)}
    end
  end

  def spread(%Money{}, portions, _options) when is_integer(portions) do
    {:error, {ArgumentError, "Cannot spread money across #{portions} portions"}}
  end

  def spread(%Money{}, portions, _options) do
    {:error, {ArgumentError, "Cannot spread money across #{inspect(portions)}"}}
  end

  def spread(other, _portions, _options) do
    {:error, {Money.Invalid, "Cannot spread #{inspect(other)}"}}
  end

  # Digital tokens are not rounded. Any other amount is rounded as
  # `round/2` rounds it, which is what the shares add up to, and
  # `Money.Rounding.spread_decimal/5` rounds every share once, exactly.
  # Its errors are turned into messages.
  defp spread_money(%Money{currency: token_id} = money, portions, _options)
       when is_digital_token(token_id) do
    with {:ok, decimals} <- portion_decimals(portions) do
      spread_token(money, decimals)
    end
  end

  defp spread_money(%Money{currency: code, amount: amount}, portions, options) do
    with {:ok, {digits, increment, rounding_mode}} <- rounding_terms(code, options),
         {:ok, decimals} <- portion_decimals(portions),
         {:ok, rounded} <- round_amount(amount, code, options) do
      rounded
      |> Money.Rounding.spread_decimal(decimals, digits, increment, rounding_mode)
      |> spread_result(code, amount, portions)
    end
  end

  defp spread_result({:ok, shares}, code, _amount, _portions) do
    Enum.map(shares, &%Money{currency: code, amount: &1})
  end

  defp spread_result({:error, reason}, _code, amount, portions) do
    {:error, spread_error(reason, amount, portions)}
  end

  # A token's shares, last portion first: what remains less the amount
  # times the portions before it over the total, to 34 digits.
  defp spread_token(%Money{currency: token_id, amount: amount}, decimals) do
    amount
    |> token_spread(decimals)
    |> spread_result(token_id, amount, decimals)
  end

  defp token_spread(amount, decimals) do
    with {:ok, lowest} <- Money.Rounding.lowest_exponent(decimals, @maximum_exponent) do
      scaled = Money.Rounding.scale_portions(decimals, lowest)
      {total, priors} = Money.Rounding.prior_sums(scaled)
      token_shares(priors, amount, total, amount, [])
    end
  end

  defp token_shares(_priors, _amount, 0, _remaining, _shares) do
    {:error, :zero_portions}
  end

  defp token_shares([], _amount, _total, remaining, shares) do
    {:ok, [remaining | shares]}
  end

  defp token_shares([prior | priors], amount, total, remaining, shares) do
    with {:ok, owed} <- Money.Arithmetic.mult(amount, Decimal.new(prior)),
         {:ok, owed} <- Money.Arithmetic.div(owed, Decimal.new(total)),
         {:ok, share} <- Money.Arithmetic.sub(remaining, owed) do
      token_shares(priors, amount, total, owed, [share | shares])
    end
  end

  # Portions are all numbers, or all monies in one currency, as decimals.
  defp portion_decimals([%Money{currency: currency} | _] = portions) do
    portion_amounts(portions, currency, [])
  end

  defp portion_decimals(portions) do
    portion_numbers(portions, [])
  end

  defp portion_amounts([], _currency, amounts) do
    {:ok, Enum.reverse(amounts)}
  end

  defp portion_amounts([%Money{currency: currency, amount: amount} | rest], currency, amounts) do
    portion_amounts(rest, currency, [amount | amounts])
  end

  defp portion_amounts([other | _rest], _currency, _amounts) do
    {:error, mixed_portions(other)}
  end

  defp portion_amounts(improper_tail, _currency, _amounts) do
    {:error, mixed_portions(improper_tail)}
  end

  defp portion_numbers([], numbers) do
    {:ok, Enum.reverse(numbers)}
  end

  defp portion_numbers([number | rest], numbers) when is_integer(number) do
    portion_numbers(rest, [Decimal.new(number) | numbers])
  end

  defp portion_numbers([number | rest], numbers) when is_float(number) do
    portion_numbers(rest, [Decimal.from_float(number) | numbers])
  end

  # `Money.Rounding.lowest_exponent/2` refuses one that is not finite.
  defp portion_numbers([%Decimal{} = number | rest], numbers) do
    portion_numbers(rest, [number | numbers])
  end

  defp portion_numbers([other | _rest], _numbers) do
    {:error, mixed_portions(other)}
  end

  defp portion_numbers(improper_tail, _numbers) do
    {:error, mixed_portions(improper_tail)}
  end

  defp mixed_portions(portion) do
    {ArgumentError,
     "Portions must all be numbers or all be monies of one currency. Found #{inspect(portion)}"}
  end

  defp spread_error(:zero_portions, _amount, _portions) do
    {ArgumentError, "Cannot spread money across portions that sum to zero"}
  end

  defp spread_error(:exponent_out_of_range, %Decimal{exp: exp} = amount, _portions)
       when exp > @maximum_exponent do
    rounding_error(:exponent_out_of_range, amount)
  end

  defp spread_error(:exponent_out_of_range, _amount, portions) do
    {ArgumentError,
     "Cannot spread money across #{inspect(portions)}: an exponent is outside the range " <>
       "#{@minimum_exponent} to #{@maximum_exponent}"}
  end

  defp spread_error(:infinite_amount, amount, _portions) do
    rounding_error(:infinite_amount, amount)
  end

  defp spread_error(_reason, amount, portions) do
    {ArgumentError, "Cannot spread #{inspect(amount)} across #{inspect(portions)}"}
  end

  @doc """
  Round a `Money` value into the acceptable range for the requested currency.

  ### Arguments

  * `money` is any `t:Money.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:rounding_mode` that defines how the number will be rounded.
    One of `:down`, `:half_up`, `:half_even`, `:ceiling`, `:floor`,
    `:half_down` or `:up`, as in `Decimal.Context`. The default is
    `:half_even` which is also known as "banker's rounding".

  * `:currency_digits` which determines the digits and the increment
    to round to. The valid options are `:accounting` for CLDR's digits
    and increment, `:cash` for CLDR's cash digits and cash increment,
    `:iso` for the ISO 4217 digits, or CLDR's digits for a currency
    that ISO 4217 does not list, or an integer number of digits from
    `0` to `6143`. `:iso` and an integer have no increment. The default
    is `:accounting`, as it is for `Money.to_string/2`.

  ### Notes

  The money is rounded by `Localize.Currency.round/3`, with the digits
  and increment that `Money.to_string/2` formats with. So a rounded
  money is written as the unrounded one is, given the same options.

  The amount is rounded to the currency digits that `:currency_digits`
  selects. Most currencies round to the last of those digits, but some
  have a rounding increment for cash: `:CHF` rounds to `0.05`, `:DKK`
  to `0.50` and `:HUF` to `5` with no decimal digits. The increment is
  applied when `:currency_digits` is `:cash`. That of a custom currency
  defined with `:round_nearest` is applied when it is `:accounting`.

  Some currencies have fewer digits in CLDR than in ISO 4217: `:IRR`
  has none and two. Give `currency_digits: :iso` for the ISO digits,
  which are the default of `Money.to_integer_exp/2` and
  `Money.from_integer/3`.

  An amount is rounded once, to the multiple of the increment that
  `:rounding_mode` chooses for the amount itself, and the result keeps
  the currency digits. So `:DKK` 1.749 in cash is 1.50, the nearer
  multiple, and not 2.00 as rounding to 1.75 first would give.

  Rounding is exact and does not use the caller's `Decimal.Context`,
  so an amount wider than its precision is rounded without loss. A
  negative amount that rounds to zero is a negative zero, written as
  "-$0.00". A `NaN` amount is returned unchanged.

  Digital tokens (crypto currencies) do not have formal definitions
  of decimal digits or rounding strategies. Therefore the `money` is
  returned unmodified.

  ### Returns

  * a rounded `t:Money.t/0`, or

  * `{:error, {exception, message}}` if the money's currency cannot
    be resolved or has invalid digits or an invalid rounding
    increment, an option is invalid, the amount is infinite or its
    exponent is outside `-6176` to `6144`, or `money` is not a
    `t:Money.t/0`.

  ### Examples

      iex> Money.round Money.new("123.73", :CHF), currency_digits: :cash
      Money.new(:CHF, "123.75")

      iex> Money.round Money.new("123.73", :HUF), currency_digits: :cash
      Money.new(:HUF, "125")

      iex> Money.round Money.new("1.749", :DKK), currency_digits: :cash
      Money.new(:DKK, "1.50")

      iex> Money.round Money.new("123.73", :CHF), currency_digits: 0
      Money.new(:CHF, "124")

      iex> Money.round Money.new("123.7456", :CHF)
      Money.new(:CHF, "123.75")

      iex> Money.round Money.new("123.7456", :JPY)
      Money.new(:JPY, "124")

      iex> Money.round Money.new("123.7456", :IRR)
      Money.new(:IRR, "124")

      iex> Money.round Money.new("123.7456", :IRR), currency_digits: :iso
      Money.new(:IRR, "123.75")

  """
  @spec round(Money.t(), Keyword.t()) :: Money.t() | {:error, {module(), binary()}}
  def round(money, opts \\ [])

  # Digital tokens don't have rounding
  def round(%Money{currency: token_id} = money, _opts) when is_digital_token(token_id) do
    money
  end

  def round(%Money{} = money, options) do
    if Keyword.keyword?(options) do
      round_money(money, options)
    else
      {:error, invalid_options_error(options)}
    end
  end

  def round(other, _options) do
    {:error, {Money.Invalid, "Cannot round #{inspect(other)}"}}
  end

  defp round_money(%Money{currency: code, amount: amount}, options) do
    with {:ok, rounded} <- round_amount(amount, code, options) do
      %Money{currency: code, amount: rounded}
    end
  end

  # The digits, the increment and the rounding mode `split/3`, `spread/3`
  # and `to_integer_exp/2` round with. `Localize.Currency` chooses the
  # digits and the increment, as it does for `round/2` and for formatting.
  defp rounding_terms(code, options) do
    with {:ok, currency} <- Money.Currency.currency_for_code(code),
         {:ok, rounding_mode} <- rounding_mode(options) do
      case Localize.Currency.rounding_terms(currency, options) do
        {:ok, {digits, increment}} -> {:ok, {digits, increment, rounding_mode}}
        {:error, exception} -> {:error, localize_error(exception, code)}
      end
    end
  end

  # Only `nil`, or leaving the option out, means the default.
  defp rounding_mode(options) do
    case Keyword.get(options, :rounding_mode) do
      nil -> {:ok, @default_rounding_mode}
      mode when mode in @rounding_modes -> {:ok, mode}
      other -> {:error, invalid_rounding_mode_error(other)}
    end
  end

  defp invalid_rounding_mode_error(rounding_mode) do
    {ArgumentError, "Invalid :rounding_mode. Found #{inspect(rounding_mode)}"}
  end

  # Localize rounds the amount, once and exactly, with integers alone, so
  # the caller's Decimal context cannot change the result. It returns an
  # infinite amount unchanged, which is an error here, and relies on the
  # fields of the Decimal being valid ones.
  defp round_amount(%Decimal{sign: sign, coef: coef, exp: exp} = amount, code, options)
       when sign in [1, -1] and is_integer(exp) and
              ((is_integer(coef) and coef >= 0) or coef in [:NaN, :inf]) do
    with {:ok, currency} <- Money.Currency.currency_for_code(code),
         {:ok, _rounding_mode} <- rounding_mode(options) do
      case Localize.Currency.round(amount, currency, options) do
        {:ok, %Decimal{coef: :inf}} -> {:error, rounding_error(:infinite_amount, amount)}
        {:ok, rounded} -> {:ok, rounded}
        {:error, exception} -> {:error, localize_error(exception, code)}
      end
    end
  end

  defp round_amount(amount, _code, _options) do
    {:error, rounding_error(:invalid_arguments, amount)}
  end

  # The errors of `Localize.Currency.round/3` and `rounding_terms/2`: an
  # invalid option, an amount whose exponent is out of range, or a custom
  # currency whose digits or increment are invalid.
  defp localize_error(
         %Localize.InvalidValueError{expected: :currency_digits, value: digits},
         _code
       ) do
    invalid_digits_error(digits)
  end

  defp localize_error(%Localize.InvalidValueError{expected: :rounding_mode, value: mode}, _code) do
    invalid_rounding_mode_error(mode)
  end

  defp localize_error(%Localize.InvalidValueError{value: %Decimal{exp: exp} = amount}, _code)
       when exp > @maximum_exponent or exp < @minimum_exponent do
    rounding_error(:exponent_out_of_range, amount)
  end

  defp localize_error(%Localize.InvalidValueError{value: %Decimal{}} = exception, _code) do
    {Money.InvalidAmountError, Exception.message(exception)}
  end

  defp localize_error(exception, code) do
    {Money.InvalidCurrencyError,
     "The currency #{inspect(code)} cannot be rounded. #{Exception.message(exception)}"}
  end

  defp rounding_error(:infinite_amount, _amount) do
    {Money.InvalidAmountError, "Cannot round an infinite amount"}
  end

  defp rounding_error(:exponent_out_of_range, %Decimal{exp: exp}) when exp < 0 do
    {Money.InvalidAmountError,
     "Cannot round an amount with exponent #{exp}. The smallest exponent is #{@minimum_exponent}"}
  end

  defp rounding_error(:exponent_out_of_range, %Decimal{exp: exp}) do
    {Money.InvalidAmountError,
     "Cannot round an amount with exponent #{exp}. The largest exponent is #{@maximum_exponent}"}
  end

  defp rounding_error(:invalid_arguments, amount) do
    {Money.InvalidAmountError, "Cannot round amount #{inspect(amount)}"}
  end

  @doc """
  Set the fractional part of a `Money`.

  ### Arguments

  * `money` is any `t:Money.t/0`.

  * `fraction` is an integer amount that will be set
    as the fraction of the `money`. The default is `0`.

  ### Notes

  The integer part of the `money` is kept and its fraction is
  replaced by `fraction`, counted in units of the currency's last
  decimal digit. So for a currency with 2 decimal digits `fraction`
  is from `0` to `99`, for one with 3 digits from `0` to `999`, and
  for one with no digits only `0`. The result has the currency's
  digits and the sign of the `money`.

  A `NaN` amount is returned unchanged.

  ### Returns

  * a `t:Money.t/0` with the fractional part set to `fraction`, or

  * `{:error, {exception, message}}` if `fraction` is invalid for
    the money's currency, the currency cannot be resolved, the amount
    is infinite or its exponent is above `6144`, or `money` is not a
    `t:Money.t/0`.

  The arithmetic is `Money.Rounding.put_fraction_decimal/3`.

  ### Examples

      iex> Money.put_fraction Money.new(:USD, "2.49"), 99
      Money.new(:USD, "2.99")

      iex> Money.put_fraction Money.new(:USD, "2.51"), 0
      Money.new(:USD, "2.00")

      iex> Money.put_fraction Money.new(:KWD, "2.4"), 50
      Money.new(:KWD, "2.050")

      iex> Money.put_fraction Money.new(:USD, "2.49"), 999
      {:error,
       {Money.InvalidAmountError,
        "A fraction of 999 is invalid for currency :USD, which has 2 digits"}}

  """
  @spec put_fraction(Money.t(), non_neg_integer()) ::
          Money.t() | {:error, {module(), String.t()}}
  def put_fraction(money, fraction \\ 0)

  def put_fraction(%Money{amount: %Decimal{coef: :NaN}} = money, _fraction) do
    money
  end

  def put_fraction(%Money{currency: code, amount: %Decimal{} = amount} = money, fraction) do
    with {:ok, currency} <- Money.Currency.currency_for_code(code) do
      digits = currency.digits

      case Money.Rounding.put_fraction_decimal(within_range(amount), digits, fraction) do
        {:ok, decimal} ->
          %{money | amount: decimal}

        {:error, :invalid_fraction} ->
          {:error,
           {Money.InvalidAmountError,
            "A fraction of #{inspect(fraction)} is invalid for currency #{inspect(code)}, " <>
              "which has #{inspect(digits)} digits"}}

        {:error, _reason} ->
          {:error, {Money.InvalidAmountError, "Cannot set the fraction of #{inspect(amount)}"}}
      end
    end
  end

  def put_fraction(other, _fraction) do
    {:error, {Money.Invalid, "Cannot set the fraction of #{inspect(other)}"}}
  end

  # An amount with an exponent below -6176 has the integer part it has
  # at exponent -6176 with its coefficient truncated, so it is scaled
  # there first. An amount below one is scaled to zero, so `10` is never
  # raised to a huge power.
  defp within_range(%Decimal{sign: sign, coef: coef, exp: exp})
       when is_integer(coef) and coef >= 0 and is_integer(exp) and exp < @minimum_exponent do
    shift = @minimum_exponent - exp

    if shift > byte_size(Integer.to_string(coef)) do
      %Decimal{sign: sign, coef: 0, exp: @minimum_exponent}
    else
      %Decimal{
        sign: sign,
        coef: Kernel.div(coef, Integer.pow(10, shift)),
        exp: @minimum_exponent
      }
    end
  end

  defp within_range(amount) do
    amount
  end

  @doc """
  Localizes a `Money` by converting it to the currency
  of the specified locale.

  ### Arguments

  * `money` is any `t:Money.t/0` struct returned by `Money.Currency.new/2`.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any valid locale returned by `Localize.supported_locales/0`
    or a `Localize.LanguageTag` struct.
    The default is `Localize.get_locale/0`.

  ### Returns

  * `{:ok, localized_money}` or

  * `{:error, {exception, reason}}`

  ### Example

  `localize/2` converts with the latest exchange rates. Where they are
  1 for USD and 0.92 for EUR:

      Money.localize(Money.new(:USD, 100), locale: "de")
      #=> {:ok, Money.new(:EUR, "92.00")}

  """
  @doc since: "5.12.0"

  @spec localize(t(), Keyword.t()) ::
          {:ok, t()} | {:error, {module(), String.t()}} | {:error, Exception.t()}
  def localize(money, options \\ [])

  def localize(%Money{} = money, options) when is_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, locale} <- Localize.validate_locale(locale),
         {:ok, currency} <- Localize.Currency.currency_from_locale(locale) do
      to_currency(money, currency)
    end
  end

  def localize(%Money{}, options) do
    {:error, invalid_options_error(options)}
  end

  def localize(money, _options) do
    {:error, invalid_error(:not_money, "localize", money)}
  end

  @doc """
  Convert `money` from one currency to another.

  ### Arguments

  * `money` is any `t:Money.t/0` struct returned by `Money.Currency.new/2`.

  * `to_currency` is a valid currency code into which the `money` is converted.

  * `rates` is a `Map` of currency rates where the map key is an upcased
    atom or string and the value is a Decimal conversion factor.  The default is the
    latest available exchange rates returned from `Money.ExchangeRates.latest_rates/0`.

  ### Converting to a currency defined in a locale

  To convert a `Money` to a currency defined by a locale,
  `Localize.Currency.currency_from_locale/1` can be called with
  a `t:Localize.LanguageTag.t/0` parameter. It will return
  the currency configured for that locale.

  ### Returns

  * `{:ok, money}` with the converted `t:Money.t/0`, or

  * `{:error, {exception, message}}`.

  ### Examples

      iex> Money.to_currency(Money.new(:USD, 100), :AUD,
      ...>   %{USD: Decimal.new(1), AUD: Decimal.from_float(0.7345)})
      {:ok, Money.new(:AUD, "73.4500")}

      iex> Money.to_currency(Money.new("USD", 100), "AUD",
      ...>   %{"USD" => Decimal.new(1), "AUD" => Decimal.from_float(0.7345)})
      {:ok, Money.new(:AUD, "73.4500")}

      iex> Money.to_currency(Money.new(:USD, 100), :AUDD,
      ...>   %{USD: Decimal.new(1), AUD: Decimal.from_float(0.7345)})
      {:error, {Money.UnknownCurrencyError, "The currency :AUDD is not known."}}

      iex> Money.to_currency(Money.new(:USD, 100), :CHF,
      ...>   %{USD: Decimal.new(1), AUD: Decimal.from_float(0.7345)})
      {:error, {Money.ExchangeRateError,
        "No exchange rate is available for currency :CHF"}}

  """
  @spec to_currency(
          Money.t(),
          currency_reference(),
          ExchangeRates.t() | {:ok, ExchangeRates.t()} | {:error, {module(), String.t()}}
        ) :: {:ok, Money.t()} | {:error, {module(), String.t()}}

  def to_currency(money, to_currency, rates \\ Money.ExchangeRates.latest_rates())

  def to_currency(%Money{} = money, currency, {:ok, %{} = rates}) do
    to_currency(money, currency, rates)
  end

  def to_currency(_money, _to_currency, {:error, reason}) do
    {:error, reason}
  end

  def to_currency(%Money{amount: amount}, _to_currency, _rates)
      when not is_struct(amount, Decimal) do
    {:error, invalid_amount_error(amount)}
  end

  def to_currency(%Money{currency: currency} = money, currency, _rates) do
    {:ok, money}
  end

  def to_currency(%Money{}, _to_currency, rates) when not is_map(rates) do
    {:error, invalid_rates_error(rates)}
  end

  def to_currency(%Money{currency: from_currency, amount: amount} = money, to_currency, rates)
      when is_atom(to_currency) or (is_digital_token(to_currency) and is_map(rates)) do
    with {:ok, to_currency_code} <- validate_currency(to_currency),
         {:ok, from_rate, to_rate} <- conversion_rates(from_currency, to_currency_code, rates),
         {:ok, converted_amount} <- convert_amount(amount, from_rate, to_rate) do
      {:ok, %{money | currency: to_currency, amount: converted_amount}}
    end
  end

  def to_currency(%Money{} = money, to_currency, %{} = rates)
      when is_binary(to_currency) do
    with {:ok, currency_code} <- validate_currency(to_currency) do
      to_currency(money, currency_code, rates)
    end
  end

  def to_currency(%Money{}, to_currency, _rates) do
    {:error, unknown_currency_error(to_currency)}
  end

  def to_currency(money, _to_currency, _rates) do
    {:error, invalid_error(:not_money, "convert", money)}
  end

  @doc """
  Convert `money` from one currency to another or raises on error.

  ### Arguments

  * `money` is any `t:Money.t/0` struct returned by `Money.Currency.new/2`.

  * `to_currency` is a valid currency code into which the `money` is converted.

  * `rates` is a `Map` of currency rates where the map key is an upcased
    atom or string and the value is a Decimal conversion factor.  The default is the
    latest available exchange rates returned from `Money.ExchangeRates.latest_rates/0`.

  ### Returns

  * the converted `t:Money.t/0`, or

  * raises an exception.

  ### Examples

      iex> Money.to_currency! Money.new(:USD, 100), :AUD,
      ...>   %{USD: Decimal.new(1), AUD: Decimal.from_float(0.7345)}
      Money.new(:AUD, "73.4500")

      iex> Money.to_currency! Money.new("USD", 100), "AUD",
      ...>   %{"USD" => Decimal.new(1), "AUD" => Decimal.from_float(0.7345)}
      Money.new(:AUD, "73.4500")

      => Money.to_currency! Money.new(:USD, 100), :ZZZ,
           %{USD: Decimal.new(1), AUD: Decimal.from_float(0.7345)}
      ** (Money.UnknownCurrencyError) The currency :ZZZ is not known.

  """
  @spec to_currency!(
          Money.t(),
          currency_reference(),
          ExchangeRates.t() | {:ok, ExchangeRates.t()} | {:error, {module(), String.t()}}
        ) :: Money.t() | no_return

  def to_currency!(money, to_currency, rates \\ Money.ExchangeRates.latest_rates())

  def to_currency!(%Money{} = money, currency, rates) do
    case to_currency(money, currency, rates) do
      {:ok, money} -> money
      {:error, {exception, reason}} -> raise exception, reason
    end
  end

  @doc """
  Returns the effective cross-rate to convert from one currency
  to another.

  ### Arguments

  * `from` is any `t:Money.t/0` struct returned by `Money.Currency.new/2` or a valid
     currency code.

  * `to_currency` is a valid currency code into which the `money` is converted.

  * `rates` is a `Map` of currency rates where the map key is an upcased
    atom or string and the value is a Decimal conversion factor.  The default is the
    latest available exchange rates returned from `Money.ExchangeRates.latest_rates/0`.

  ### Returns

  * `{:ok, rate}` where `rate` is a `t:Decimal.t/0`, or

  * `{:error, {exception, message}}`.

  ### Examples

      Money.cross_rate(Money.new(:USD, 100), :AUD, %{USD: Decimal.new(1), AUD: Decimal.new("0.7345")})
      {:ok, Decimal.new("0.7345")}

      Money.cross_rate Money.new(:USD, 100), :ZZZ, %{USD: Decimal.new(1), AUD: Decimal.new(0.7345)}
      ** (Money.UnknownCurrencyError) The currency :ZZZ is not known.

  """
  @spec cross_rate(
          Money.t() | currency_reference(),
          currency_reference(),
          ExchangeRates.t() | {:ok, ExchangeRates.t()}
        ) :: {:ok, Decimal.t()} | {:error, {module(), String.t()}}

  def cross_rate(from, to, rates \\ Money.ExchangeRates.latest_rates())

  def cross_rate(from, to, {:ok, rates}) do
    cross_rate(from, to, rates)
  end

  def cross_rate(%Money{currency: from_currency}, to_currency, %{} = rates) do
    cross_rate(from_currency, to_currency, rates)
  end

  def cross_rate(from_currency, to_currency, %{} = rates) do
    with {:ok, from_rate, to_rate} <- conversion_rates(from_currency, to_currency, rates) do
      case Money.Arithmetic.cross_rate(from_rate, to_rate) do
        {:ok, rate} ->
          {:ok, rate}

        {:error, reason} ->
          {:error,
           {ArgumentError,
            "Cannot compute the cross rate from #{inspect(from_currency)} " <>
              "to #{inspect(to_currency)}: #{arithmetic_reason(reason)}"}}
      end
    end
  end

  def cross_rate(_from, _to, {:error, reason}) do
    {:error, reason}
  end

  def cross_rate(_from, _to, rates) do
    {:error, invalid_rates_error(rates)}
  end

  defp conversion_rates(from_currency, to_currency, rates) do
    with {:ok, from_code} <- validate_currency(from_currency),
         {:ok, to_code} <- validate_currency(to_currency),
         {:ok, from_rate} <- get_rate(from_code, rates),
         {:ok, to_rate} <- get_rate(to_code, rates) do
      {:ok, from_rate, to_rate}
    end
  end

  # The amount times the rate of the currency converted to, divided by
  # the rate of the currency converted from: the product is exact, so the
  # division is the only rounding. Multiplying by the cross rate instead
  # would carry that rate's own rounding into the amount.
  # The rates are positive finite decimals by now (`get_rate/2`), so
  # `:not_finite` comes from a NaN or infinite amount, which converts
  # with Decimal as before.
  defp convert_amount(amount, from_rate, to_rate) do
    description = "Cannot convert money"

    case Money.Arithmetic.convert(amount, from_rate, to_rate) do
      {:ok, converted} ->
        {:ok, converted}

      {:error, :not_finite} ->
        decimal_result(fn -> Decimal.div(Decimal.mult(amount, to_rate), from_rate) end, description)

      {:error, reason} ->
        {:error, {ArgumentError, "#{description}: #{arithmetic_reason(reason)}"}}
    end
  end

  @doc """
  Returns the effective cross-rate to convert from one currency
  to another.

  ### Arguments

  * `from` is any `t:Money.t/0` struct returned by `Money.Currency.new/2` or a valid
     currency code.

  * `to_currency` is a valid currency code into which the `money` is converted.

  * `rates` is a `Map` of currency rates where the map key is an upcased
    atom or string and the value is a Decimal conversion factor.  The default is the
    latest available exchange rates returned from `Money.ExchangeRates.latest_rates/0`.

  ### Returns

  * the cross rate as a `t:Decimal.t/0`, or

  * raises an exception.

  ### Examples

      iex> Money.cross_rate!(Money.new(:USD, 100), :AUD, %{USD: Decimal.new(1), AUD: Decimal.new("0.7345")})
      Decimal.new("0.7345")

      iex> Money.cross_rate!(:USD, :AUD, %{USD: Decimal.new(1), AUD: Decimal.new("0.7345")})
      Decimal.new("0.7345")

      Money.cross_rate Money.new(:USD, 100), :ZZZ, %{USD: Decimal.new(1), AUD: Decimal.new("0.7345")}
      ** (Money.UnknownCurrencyError) The currency :ZZZ is not known.

  """
  @spec cross_rate!(
          Money.t() | currency_reference(),
          currency_reference(),
          ExchangeRates.t() | {:ok, ExchangeRates.t()}
        ) :: Decimal.t() | no_return

  def cross_rate!(from, to_currency, rates \\ Money.ExchangeRates.latest_rates())

  def cross_rate!(from, to_currency, rates) do
    cross_rate(from, to_currency, rates)
    |> do_cross_rate!
  end

  defp do_cross_rate!({:ok, rate}) do
    rate
  end

  defp do_cross_rate!({:error, {exception, reason}}) do
    raise exception, reason
  end

  @doc """
  Normalizes the underlying decimal amount in a
  given `t:Money.t/0`.

  This will normalize the coefficient and exponent of the
  decimal amount in a standard way that may aid in
  native comparison of `t:Money.t/0` items.

  ### Arguments

  * `money` is any `t:Money.t/0`.

  ### Returns

  * a `t:Money.t/0` with a normalized amount, or

  * `{:error, {exception, message}}` if `money` is not a money or its
    amount is not a `t:Decimal.t/0`.

  ### Examples

      iex> x = %Money{currency: :USD, amount: %Decimal{sign: 1, coef: 42, exp: 0}}
      Money.new(:USD, "42")
      iex> y = %Money{currency: :USD, amount: %Decimal{sign: 1, coef: 4200000000, exp: -8}}
      Money.new(:USD, "42.00000000")
      iex> x == y
      false
      iex> y = Money.normalize(x)
      Money.new(:USD, "42")
      iex> x == y
      true

  """
  @spec normalize(Money.t()) :: Money.t() | {:error, {module(), String.t()}}
  @doc since: "5.0.0"

  def normalize(%Money{amount: %Decimal{} = amount} = money) do
    %{money | amount: Money.Arithmetic.normalize(amount)}
  end

  def normalize(money) do
    {:error, invalid_error(:invalid_amount, "normalize", money)}
  end

  @deprecated "Use Money.normalize/1 instead."
  @spec reduce(Money.t()) :: Money.t() | {:error, {module(), String.t()}}
  def reduce(money) do
    normalize(money)
  end

  @doc """
  Returns a tuple comprising the currency code, integer amount,
  exponent and remainder.

  Some services require submission of money items as an integer
  with an implied exponent that is appropriate to the currency.

  Rather than return only the integer, `Money.to_integer_exp`
  returns the currency code, integer, exponent and remainder.
  The remainder is included because to return an integer
  money with an implied exponent the `Money` has to be rounded
  potentially leaving a remainder.

  > #### The default digits differ from the rest of Money {: .warning}
  >
  > `to_integer_exp/2` and `from_integer/3` default to
  > `currency_digits: :iso`, the ISO 4217 digits. `Money.round/2`,
  > `Money.split/3`, `Money.spread/3` and `Money.to_string/2` default to
  > `currency_digits: :accounting`, the CLDR digits.
  >
  > The integer has no decimal point, so whoever receives it must know
  > how many of its digits are decimals. Payment services and other
  > financial systems take that number from ISO 4217. CLDR describes how
  > amounts are written for people, and gives some currencies fewer
  > digits. With the CLDR digits, COP 1234 would be the integer `1234`,
  > which a service that counts in ISO digits reads as COP 12.34.
  >
  > The two are the same for most currencies. They differ for `:COP`,
  > `:HUF`, `:IDR`, `:IQD` and others, listed in the
  > [upgrading guide](upgrading.html#rounding-and-formatting-agree).
  > For those, an amount that is not rounded first can give an integer
  > that is not the amount `Money.to_string/2` shows: COP 1234.56 is
  > shown as 1,235 and gives `123456`. Call `Money.round/2` first to
  > send the amount shown. If the service counts in other digits, give
  > `:currency_digits`, and give the same value to both functions.

  ### Arguments

  * `money` is any `t:Money.t/0` struct returned by `Money.Currency.new/2`.

  * `options` is a keyword list of options.

  ### Options

  The options are those of `Money.round/2`, except that the default of
  `:currency_digits` is `:iso`, for the
  [ISO 4217](https://en.wikipedia.org/wiki/ISO_4217) digits that such
  services expect, and not `:accounting`.

  ### Notes

  * Since the returned integer is expected to have the implied fractional
    digits the `Money` needs to be rounded which is what this function does.

  ### Returns

  * a tuple of the form `{currency_code, integer, exponent, remainder}`, or

  * `{:error, {exception, message}}` if the money's currency cannot
    be resolved, the options are invalid, the amount is not finite or
    `money` is not a `t:Money.t/0`.

  ### Examples

      iex> m = Money.new(:USD, "200.012356")
      Money.new(:USD, "200.012356")
      iex> Money.to_integer_exp(m)
      {:USD, 20001, -2, Money.new(:USD, "0.002356")}

      iex> m = Money.new(:USD, "200.00")
      Money.new(:USD, "200.00")
      iex> Money.to_integer_exp(m)
      {:USD, 20000, -2, Money.new(:USD, "0.00")}

      iex> m = Money.new(:COP, "1234.56")
      Money.new(:COP, "1234.56")
      iex> Money.to_integer_exp(m)
      {:COP, 123456, -2, Money.new(:COP, "0.00")}
      iex> m |> Money.round() |> Money.to_integer_exp()
      {:COP, 123500, -2, Money.new(:COP, "0")}
      iex> Money.to_integer_exp(m, currency_digits: :accounting)
      {:COP, 1235, 0, Money.new(:COP, "-0.44")}

  """
  @spec to_integer_exp(Money.t(), Keyword.t()) ::
          {atom() | String.t(), integer(), integer(), Money.t()}
          | {:error, {module(), String.t()}}
  def to_integer_exp(money, options \\ [])

  def to_integer_exp(%Money{currency: code, amount: amount}, options) do
    # `Money.Rounding.integer_exp_decimal/4` rounds as `round/2` does and
    # returns the integer and the remainder with integer arithmetic, so
    # every digit is kept whatever the caller's `Decimal.Context`.
    with :ok <- check_options(options),
         {:ok, {digits, increment, rounding_mode}} <-
           rounding_terms(code, default_to_iso_digits(options)),
         {:ok, {integer, remainder}} <-
           integer_exp_amount(amount, digits, increment, rounding_mode) do
      {code, integer, -digits, %Money{currency: code, amount: remainder}}
    end
  end

  def to_integer_exp(other, _options) do
    {:error, {Money.Invalid, "Cannot convert #{inspect(other)} to an integer"}}
  end

  defp check_options(options) do
    if Keyword.keyword?(options) do
      :ok
    else
      {:error, invalid_options_error(options)}
    end
  end

  # Services that take money as an integer count it in ISO 4217 digits, so
  # `to_integer_exp/2` and `from_integer/3` default to those digits.
  defp default_to_iso_digits(options) do
    if is_nil(options[:currency_digits]) do
      Keyword.put(options, :currency_digits, :iso)
    else
      options
    end
  end

  defp integer_exp_amount(amount, digits, increment, rounding_mode) do
    case Money.Rounding.integer_exp_decimal(amount, digits, increment, rounding_mode) do
      {:ok, integer_and_remainder} ->
        {:ok, integer_and_remainder}

      {:error, :not_finite} ->
        {:error, {Money.InvalidAmountError, "Cannot convert #{inspect(amount)} to an integer"}}

      {:error, reason} ->
        {:error, rounding_error(reason, amount)}
    end
  end

  @doc """
  Convert an integer representation of money into a `Money` struct.

  > #### The default digits differ from the rest of Money {: .warning}
  >
  > `from_integer/3` and `to_integer_exp/2` default to
  > `currency_digits: :iso`, the ISO 4217 digits. `Money.round/2`,
  > `Money.split/3`, `Money.spread/3` and `Money.to_string/2` default to
  > `currency_digits: :accounting`, the CLDR digits.
  >
  > An integer does not say how many of its digits are decimals. Payment
  > services and other financial systems take that number from ISO 4217,
  > where CLDR describes how amounts are written for people and gives
  > some currencies fewer digits. ISO 4217 gives `:COP` two digits and
  > CLDR none, so `123400` is COP 1234 by default, and would be
  > COP 123400 with the CLDR digits.
  >
  > The two are the same for most currencies. They differ for `:COP`,
  > `:HUF`, `:IDR`, `:IQD` and others, listed in the
  > [upgrading guide](upgrading.html#rounding-and-formatting-agree). If
  > the integer was made with other digits, give `:currency_digits`.

  ### Arguments

  * `integer` is an integer representation of a money amount including
    any decimal digits.  ie. `20000` would be interpreted to mean `$200.00`
    if the `currency` is `:USD` and no `:currency_digits` option
    was provided.

  * `currency` is the currency code for the `integer`.  The assumed
    decimal precision is the ISO 4217 digits of the currency if no
    `:currency_digits` option is specified.

  * `options` is a keyword list of options.

  ### Options

  * `:currency_digits` which determines the currency precision implied
    by the `integer`. The valid options are `:cash`, `:accounting`,
    `:iso` or a non-negative integer. The default is `:iso` which uses the
    [ISO 4217](https://en.wikipedia.org/wiki/ISO_4217) definition of
    currency digits, or the CLDR definition for a currency that ISO 4217
    does not list. This is not the default of `Money.round/2`, which is
    `:accounting`.

  All other options are passed to `Money.new/3`.

  ### Returns

  * A `t:Money.t/0` struct or

  * `{:error, {exception, message}}`

  ### Notes

  * Some currencies, like the [Iraqi Dinar](https://en.wikipedia.org/wiki/Iraqi_dinar)
    have a difference in the decimal digits defined by CLDR versus
    those defined by [ISO 4217](https://en.wikipedia.org/wiki/ISO_4217). CLDR
    defines the decimal digits for `IQD` as `0` whereas ISO 4217 defines
    `3` decimal digits.

  * Since converting an integer to a money amount is very
    sensitive to the number of fractional digits specified it is
    important to be very clear about the precision of the data used
    with this function and care taken in specifying the `:currency_digits`
    option.

  ### Examples

      iex> Money.from_integer(20000, :USD)
      Money.new(:USD, "200.00")

      iex> Money.from_integer(200, :JPY)
      Money.new(:JPY, "200")

      iex> Money.from_integer(20012, :USD)
      Money.new(:USD, "200.12")

      iex> Money.from_integer(20012, :USD, currency_digits: 3)
      Money.new(:USD, "20.012")

      iex> Money.from_integer(20012, :IQD)
      Money.new(:IQD, "20.012")

      iex> Money.from_integer(123400, :COP)
      Money.new(:COP, "1234.00")

      iex> Money.from_integer(1234, :COP, currency_digits: :accounting)
      Money.new(:COP, "1234")

  """
  @spec from_integer(integer, currency_reference(), Keyword.t()) ::
          Money.t() | {:error, {module(), String.t()}}

  def from_integer(amount, currency, options \\ [])

  def from_integer(amount, currency, options) when is_integer(amount) and is_list(options) do
    options = replace_fractional_digits_with_currency_digits(options)

    with {:ok, currency} <- validate_currency(currency),
         {:ok, currency_data} <- Money.Currency.currency_for_code(currency),
         {:ok, digits, options} <- digits_from_options(currency_data, options) do
      sign = if amount < 0, do: -1, else: 1

      sign
      |> Decimal.new(Kernel.abs(amount), -digits)
      |> Money.new(currency, options)
    end
  end

  def from_integer(_amount, _currency, options) when not is_list(options) do
    {:error, invalid_options_error(options)}
  end

  def from_integer(amount, _currency, _options) do
    {:error,
     {Money.InvalidAmountError,
      "Cannot create money from #{inspect(amount)}: an integer amount is expected"}}
  end

  defp digits_from_options(currency_data, options) when is_list(options) do
    {currency_digits, other_options} =
      options
      |> default_to_iso_digits()
      |> Keyword.pop(:currency_digits)

    case Localize.Currency.rounding_terms(currency_data, currency_digits: currency_digits) do
      {:ok, {digits, _increment}} -> {:ok, digits, other_options}
      {:error, exception} -> {:error, localize_error(exception, currency_data.code)}
    end
  end

  defp invalid_digits_error(other),
    do:
      {Money.InvalidDigitsError,
       "Unknown or invalid :currency_digits option, found: #{inspect(other)}"}

  # :fractional_digits option renamed to :currency_digits for
  # consistency with Money.round/2 and `ex_cldr_numbers`

  defp replace_fractional_digits_with_currency_digits(options) do
    case Keyword.pop(options, :fractional_digits) do
      {nil, options} -> options
      {digits, options} -> Keyword.put(options, :currency_digits, digits)
    end
  end

  @doc """
  Return a zero amount `t:Money.t/0` in the given currency.

  ### Arguments

  * `money_or_currency` is either a `t:Money.t/0` or
    a currency code.

  * `options` is a keyword list of options passed
    to `Money.new/3`. The default is `[]`.

  ### Options

  The options are those of `Money.new/3`.

  ### Returns

  * a `t:Money.t/0` with a zero amount.

  ### Examples

      iex> Money.zero(:USD)
      Money.new(:USD, "0")

      iex> money = Money.new(:USD, 200)
      iex> Money.zero(money)
      Money.new(:USD, "0")

      iex> Money.zero :ZZZ
      {:error, {Money.UnknownCurrencyError, "The currency :ZZZ is not known."}}

  """
  @spec zero(currency_reference() | Money.t()) ::
          Money.t() | {:error, {module(), binary()}}
  @spec zero(currency_reference() | Money.t(), Keyword.t()) ::
          Money.t() | {:error, {module(), binary()}}

  def zero(money_or_currency_code, options \\ [])

  def zero(%Money{currency: currency_code}, options) do
    zero(currency_code, options)
  end

  def zero(currency_code, options) do
    with {:ok, currency_code} <- validate_currency(currency_code) do
      Money.new(currency_code, 0, options)
    end
  end

  @doc """
  Returns a boolean indicating if `t:Money.t/0`
  has a zero value.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`

  ### Returns

  * a `boolean` indicating if the money amount is zero, or

  * raises `ArgumentError` if `money` is not a money with a
    `t:Decimal.t/0` amount.

  ### Examples

      iex> Money.zero?(Money.new(:USD, 0))
      true

      iex> Money.zero?(Money.new(:USD, 1))
      false

      iex> Money.zero?(Money.new(:USD, -1))
      false

  """
  @doc since: "5.10.0"
  @spec zero?(Money.t()) :: boolean

  def zero?(money) do
    case predicate_amount(money, "zero?/1") do
      %Decimal{coef: 0} -> true
      %Decimal{} -> false
    end
  end

  @doc """
  Returns a boolean indicating if `t:Money.t/0`
  is an integer value (has no significant fractional
  digits).

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`

  ### Returns

  * a `boolean` indicating if the money amount is an integer value
    (has no significant fractional digits), or

  * raises `ArgumentError` if `money` is not a money with a
    `t:Decimal.t/0` amount.

  ### Examples

      iex> Money.integer?(Money.new(:USD, 0))
      true

      iex> Money.integer?(Money.new(:USD, "1.10"))
      false

  """
  @doc since: "5.10.0"
  @spec integer?(Money.t()) :: boolean

  def integer?(money) do
    money
    |> predicate_amount("integer?/1")
    |> Decimal.integer?()
  end

  @doc """
  Returns a boolean indicating if `t:Money.t/0`
  has a positive value.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`

  ### Returns

  * a `boolean` indicating if the money amount is greater than zero,
    or

  * raises `ArgumentError` if `money` is not a money with a
    `t:Decimal.t/0` amount.

  ### Examples

      iex> Money.positive?(Money.new(:USD, 1))
      true

      iex> Money.positive?(Money.new(:USD, 0))
      false

      iex> Money.positive?(Money.new(:USD, -1))
      false

  """
  @doc since: "5.10.0"
  @spec positive?(Money.t()) :: boolean

  def positive?(money) do
    case predicate_amount(money, "positive?/1") do
      %Decimal{sign: 1, coef: coef} when coef not in [0, :NaN] -> true
      %Decimal{} -> false
    end
  end

  @doc """
  Returns a boolean indicating if `t:Money.t/0`
  has a negative value.

  ### Arguments

  * `money` is any valid `t:Money.t/0` type returned
    by `Money.new/2`

  ### Returns

  * a `boolean` indicating if the money amount is less than zero, or

  * raises `ArgumentError` if `money` is not a money with a
    `t:Decimal.t/0` amount.

  ### Examples

      iex> Money.negative?(Money.new(:USD, -1))
      true

      iex> Money.negative?(Money.new(:USD, 0))
      false

      iex> Money.negative?(Money.new(:USD, 1))
      false

  """
  @doc since: "5.10.0"
  @spec negative?(Money.t()) :: boolean

  def negative?(money) do
    case predicate_amount(money, "negative?/1") do
      %Decimal{sign: -1, coef: coef} when coef not in [0, :NaN] -> true
      %Decimal{} -> false
    end
  end

  # Predicates answer a question about a money, so, like the standard
  # library's, they raise `ArgumentError` when given something else.
  defp predicate_amount(%Money{amount: %Decimal{} = amount}, _function) do
    amount
  end

  defp predicate_amount(value, function) do
    raise ArgumentError,
          "Money.#{function} expects a money with a Decimal amount. Found #{inspect(value)}"
  end

  @doc false
  @spec from_integer({atom() | String.t(), integer(), integer(), Money.t()}) ::
          Money.t() | {:error, {module(), String.t()}}
  def from_integer({currency, integer, _exponent, _remainder}) do
    from_integer(integer, currency)
  end

  @doc false
  @spec validate_currency(currency_reference(), Keyword.t()) ::
          {:ok, atom() | String.t()} | {:error, {module(), String.t()}}
  def validate_currency(currency_code, options \\ []) do
    case existing_currency_atom(currency_code) do
      nil ->
        validate_digital_token(currency_code, options, currency_not_known_error(currency_code))

      code ->
        case Localize.Currency.validate_currency(code) do
          {:ok, validated_code} -> {:ok, validated_code}
          {:error, _} -> validate_custom_currency(currency_code, code, options)
        end
    end
  end

  # Resolves a code that is not a known ISO 4217 currency: first the runtime
  # custom currency store, then the `:custom_currencies` configuration (which is
  # readable at compile time, when the store is not yet running), and finally a
  # digital token. `Money.Currency.configured?/1` decides configuration validity
  # with the same `build/2` the store uses, so a currency is accepted here if
  # and only if it would register at runtime.
  defp validate_custom_currency(currency_code, code, options) do
    case Money.Currency.Store.get(code) do
      %Localize.Currency{code: stored_code} ->
        {:ok, stored_code}

      nil ->
        if Money.Currency.configured?(code) do
          {:ok, code}
        else
          validate_digital_token(currency_code, options, currency_not_known_error(currency_code))
        end
    end
  end

  # Resolves a currency code to an existing atom without ever creating a new
  # one. A binary that has no matching atom can be neither a known ISO
  # currency nor a registered custom currency (those atoms already exist), so
  # it is returned as `nil` and treated as unknown downstream. This prevents
  # atom-table exhaustion from untrusted currency codes — see
  # `String.to_existing_atom/1`.
  defp existing_currency_atom(code) when is_atom(code) and not is_nil(code) do
    String.to_existing_atom(code |> Atom.to_string() |> String.upcase())
  rescue
    ArgumentError -> code
  end

  defp existing_currency_atom(code) when is_binary(code) do
    String.to_existing_atom(String.upcase(code))
  rescue
    ArgumentError -> nil
  end

  defp existing_currency_atom(_code) do
    nil
  end

  defp currency_not_known_error(currency) do
    {Money.UnknownCurrencyError, "The currency #{inspect(currency)} is not known."}
  end

  @doc false
  @spec unknown_currency_error(any()) :: {module(), String.t()}
  def unknown_currency_error(currency) do
    {Money.UnknownCurrencyError, "The currency #{inspect(currency)} is unknown or not supported"}
  end

  defp invalid_options_error(options) do
    {ArgumentError, "Invalid options. Found #{inspect(options)}"}
  end

  defp invalid_rates_error(rates) do
    {ArgumentError, "Invalid exchange rates. Found #{inspect(rates)}"}
  end

  @doc false
  @spec invalid_amount_error(any()) :: {module(), String.t()}
  def invalid_amount_error(amount) do
    {Money.InvalidAmountError, "Amount cannot be converted to a number: #{inspect(amount)}"}
  end

  defp invalid_money_error(param_a, param_b) do
    {Money.Invalid, "Unable to create money from #{inspect(param_a)} and #{inspect(param_b)}"}
  end

  ## Helpers

  @doc false
  @spec get_env(atom(), any()) :: any()
  def get_env(key, default \\ nil) do
    case env = Application.get_env(:ex_money, key, default) do
      {:system, env_key} ->
        System.get_env(env_key) || default

      _ ->
        env
    end
  end

  @spec get_env(atom(), any(), :integer | :maybe_integer | :module | :boolean) ::
          atom() | integer() | nil
  def get_env(key, default, :integer) do
    key
    |> get_env(default)
    |> to_integer
  end

  def get_env(key, default, :maybe_integer) do
    key
    |> get_env(default)
    |> to_maybe_integer
  end

  def get_env(key, default, :module) do
    key
    |> get_env(default)
    |> to_module()
  end

  def get_env(key, default, :boolean) do
    case get_env(key, default) do
      true ->
        true

      false ->
        false

      other ->
        raise RuntimeError,
              "[ex_money] The configuration key " <>
                "#{inspect(key)} must be either true or false. #{inspect(other)} was provided."
    end
  end

  defp to_integer(nil), do: nil
  defp to_integer(n) when is_integer(n), do: n
  defp to_integer(n) when is_binary(n), do: String.to_integer(n)

  defp to_maybe_integer(nil), do: nil
  defp to_maybe_integer(n) when is_integer(n), do: n
  defp to_maybe_integer(n) when is_atom(n), do: n
  defp to_maybe_integer(n) when is_binary(n), do: String.to_integer(n)

  defp to_module(nil), do: nil
  defp to_module(module_name) when is_atom(module_name), do: module_name

  defp to_module(module_name) when is_binary(module_name) do
    # Configuration values are developer-controlled, not untrusted input, so
    # creating an atom here cannot exhaust the atom table.
    # credo:disable-for-next-line Credo.Check.Warning.UnsafeToAtom
    Module.concat([module_name])
  end

  defp get_rate(currency, rates) do
    keys = (is_atom(currency) && [currency, Atom.to_string(currency)]) || [currency]

    found =
      rates
      |> Map.take(keys)
      |> Map.values()

    case found do
      [rate] ->
        checked_rate(currency, rate)

      _ ->
        {:error,
         {Money.ExchangeRateError,
          "No exchange rate is available for currency #{inspect(currency)}"}}
    end
  end

  # A rate may be a `Decimal`, an integer or a numeric string, and must be
  # positive and finite: a zero, negative or NaN rate would convert every
  # amount to zero, to the other sign or to NaN.
  defp checked_rate(currency, rate) do
    case rate_decimal(rate) do
      {:ok, decimal} -> positive_rate(currency, rate, decimal)
      :error -> {:error, invalid_rate_error(currency, rate)}
    end
  end

  defp positive_rate(currency, rate, decimal) do
    if Money.Arithmetic.rate?(decimal) do
      {:ok, decimal}
    else
      {:error, invalid_rate_error(currency, rate)}
    end
  end

  defp rate_decimal(%Decimal{} = rate) do
    {:ok, rate}
  end

  defp rate_decimal(rate) when is_integer(rate) do
    {:ok, Decimal.new(rate)}
  end

  defp rate_decimal(rate) when is_binary(rate) do
    case Decimal.parse(rate) do
      {decimal, ""} -> {:ok, decimal}
      _other -> :error
    end
  end

  defp rate_decimal(_rate) do
    :error
  end

  defp invalid_rate_error(currency, rate) do
    {Money.ExchangeRateError,
     "The exchange rate for #{inspect(currency)} must be a positive finite number. " <>
       "Found #{inspect(rate)}"}
  end

  # A string amount is read by Localize as `Money.parse/2` reads one, so the
  # two agree: with the separators the locale writes the currency with (and,
  # in `de-AT` and `fr-CH`, its plain-number ones too), and with groups of
  # the sizes the locale writes. What could be two amounts is refused rather
  # than one guessed: "0.5" or "1.23" in `de`, where "." groups, are not 5
  # and 123, and `de-AT` "1.234" could be 1234 or 1.234.
  defp parse_decimal(string, currency, options) do
    locale = options[:locale] || Localize.get_locale()

    parse_options =
      options
      |> Keyword.take([:separators])
      |> Keyword.merge(locale: locale, number: :decimal, grouping: :sizes)
      |> put_amount_currency(currency, locale)

    # A locale that is not installed is refused as itself, as an invalid
    # locale is, so the error says what to install rather than that the
    # amount is wrong.
    case Localize.Number.Parser.parse(string, parse_options) do
      {:ok, decimal} -> {:ok, decimal}
      {:error, %Localize.LocaleNotFoundInCacheError{} = error} -> {:error, error}
      {:error, _reason} -> {:error, invalid_amount_error(string)}
    end
  end

  # Only a currency Localize has data for has separators of its own. A
  # digital token's amount is written in the root locale's form ("1234.56"),
  # so it is read with the locale's separators and the root locale's, and
  # refused where they differ. Anything else is read as a plain number.
  defp put_amount_currency(parse_options, currency, locale) do
    case separators_currency(currency, locale) do
      {:ok, code} ->
        Keyword.put(parse_options, :currency, code)

      {:error, _no_separators_of_its_own} ->
        Keyword.put(parse_options, :root_separators, digital_token?(currency))
    end
  end

  defp separators_currency(currency, locale) do
    with {:ok, code} <- Localize.Currency.validate_currency(currency),
         {:ok, _currency} <-
           Localize.Currency.currency_for_code(code, locale: locale, fallback: true) do
      {:ok, code}
    end
  end

  # Return either a Decimal or nil

  # Either parameter of `new/3` may be the string amount and the other the
  # currency.
  defp string_amount(param_a, param_b, options) do
    found = string_decimal(param_a, param_b, options)

    if found == :error do
      string_decimal(param_b, param_a, options)
    else
      found
    end
  end

  # A locale that is not installed is refused as itself; any other string
  # that is not an amount leaves `new/3` to report the pair it was given.
  defp string_decimal(amount, currency, options) when is_binary(amount) do
    case parse_decimal(amount, currency, options) do
      {:ok, decimal} -> {:ok, currency, decimal}
      {:error, %Localize.LocaleNotFoundInCacheError{}} = error -> error
      {:error, _not_an_amount} -> :error
    end
  end

  defp string_decimal(_amount, _currency, _options) do
    :error
  end

  @doc false
  @app_name Money.Mixfile.project() |> Keyword.get(:app)
  @spec app_name() :: :ex_money
  def app_name do
    @app_name
  end

  @doc """
  Returns the default rounding mode, which is banker's rounding.

  ### Returns

  * `:half_even`.

  ### Example

      iex> Money.default_rounding_mode()
      :half_even

  """
  @doc since: "5.18.1"
  @spec default_rounding_mode() :: :half_even
  def default_rounding_mode do
    @default_rounding_mode
  end

  @doc false
  @spec exclude_protocol_implementation(module()) :: boolean()
  def exclude_protocol_implementation(module) when is_atom(module) do
    exclusions =
      Application.get_env(:ex_money, :exclude_protocol_implementations, []) |> List.wrap()

    module in exclusions
  end
end
