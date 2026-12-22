defmodule Money.UnknownCurrencyError do
  @moduledoc """
  Returned or raised when a currency code is neither an ISO 4217 currency, a
  digital token nor a custom currency defined with `Money.Currency.new/2`.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

defmodule Money.CurrencyAlreadyDefinedError do
  @moduledoc """
  Returned by `Money.Currency.new/2` when a custom currency with the same
  code is already defined.

  """

  defexception [:currency]

  @impl true
  def exception(bindings) when is_list(bindings) do
    struct!(__MODULE__, bindings)
  end

  @impl true
  def message(%__MODULE__{currency: currency}) do
    "The currency #{inspect(currency)} is already defined."
  end
end

defmodule Money.CurrencyNotSavedError do
  @moduledoc """
  Returned by `Money.Currency.new/2` when a custom currency cannot be saved
  because `Money.Currency.Store` is not running.

  """

  defexception [:currency]

  @impl true
  def exception(bindings) when is_list(bindings) do
    struct!(__MODULE__, bindings)
  end

  @impl true
  def message(%__MODULE__{currency: currency}) do
    "The currency #{inspect(currency)} could not be saved. Ensure Money.Currency.Store is started."
  end
end

defmodule Money.InvalidCurrencyError do
  @moduledoc """
  Returned when a currency definition cannot be used: its digits or rounding
  increment are invalid, it is not a currency, or `Money.Currency.new/2` was
  given no `:name` or an option that is not valid.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

defmodule Money.FormatError do
  @moduledoc """
  Returned by `Money.to_string/2` when a money cannot be formatted, such as a
  digital token amount.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

defmodule Money.ExchangeRateError do
  @moduledoc """
  Returned when exchange rates are not available or not usable: the exchange
  rate service is not running, no rates are known for a currency or a date, or
  a rate is not a positive finite number.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

defmodule Money.InvalidAmountError do
  @moduledoc """
  Returned when an amount cannot be used: a float given to `Money.new/3`, a
  string that is not a number, or an amount that is not finite where a finite
  one is needed.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

defmodule Money.InvalidDigitsError do
  @moduledoc """
  Returned when the `:currency_digits` option is not `:iso`, `:cash`,
  `:accounting` or a non-negative integer.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

# Public exception module; the name is part of the API and cannot be renamed
# to the `…Error` convention without a breaking change.
# credo:disable-for-next-line Credo.Check.Consistency.ExceptionNames
defmodule Money.Invalid do
  @moduledoc """
  Returned when an argument is not valid for the function: a value that is
  not a money, monies that cannot be combined, invalid options, or text
  that `Money.parse/2` finds no currency in.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

defmodule Money.ParseError do
  @moduledoc """
  Returned by `Money.parse/2` when the text cannot be parsed as a money.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

# Public exception module; the name is part of the API and cannot be renamed
# to the `…Error` convention without a breaking change.
# credo:disable-for-next-line Credo.Check.Consistency.ExceptionNames
defmodule Money.Subscription.NoCurrentPlan do
  @moduledoc """
  Returned when a subscription has no plan in effect on the date in question.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

defmodule Money.Subscription.PlanError do
  @moduledoc """
  Returned by `Money.Subscription.new/3`, `Money.Subscription.change_plan/3`
  and `Money.Subscription.current_interval_start_date/2` when a plan is not a
  valid `t:Money.Subscription.Plan.t/0`, and by
  `Money.Subscription.change_plan/3` when a subscription is not valid or a
  plan cannot be prorated.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

defmodule Money.Subscription.DateError do
  @moduledoc """
  Returned by `Money.Subscription.new/3` when the effective date is not a
  valid date, and by `Money.Subscription.change_plan/3` when that or another
  of its dates is not, or when the effective date is outside the current
  interval.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end

# Public exception module; the name is part of the API and cannot be renamed
# to the `…Error` convention without a breaking change.
# credo:disable-for-next-line Credo.Check.Consistency.ExceptionNames
defmodule Money.Subscription.PlanPending do
  @moduledoc """
  Returned by `Money.Subscription.change_plan/3` when the subscription already
  has a pending plan change. Cancel it first with
  `Money.Subscription.cancel_pending_plan/2`.

  """

  defexception [:message]

  @impl true
  def exception(message) do
    %__MODULE__{message: message}
  end
end
