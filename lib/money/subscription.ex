defmodule Money.Subscription do
  @moduledoc """
  Provides functions to create, upgrade and downgrade subscriptions
  from one plan to another.

  Since moving from one plan to another may require
  prorating the payment stream at the point of transition,
  this module is introduced to provide a single point of
  calculation of the proration in order to give clear focus
  to the issues of calculating the carry-over amount or
  the carry-over period at the point of plan change.

  ### Defining a subscription

  A subscription records this current state and history of
  all plans assigned over time to a subscriber.  The definition
  is deliberately minimal to simplify integration into applications
  that have a specific implementation of a subscription.

  A new subscription is created with `Money.Subscription.new/3`
  which has the following attributes:

  * `plan` which defines the initial plan for the subscription.
  This option is required.

  * `effective_date` which determines the effective date of
  the inital plan.  This option is required.

  * `options` which include `:created_at` and `:id` with which
    a subscription may be annotated

  ### Changing a subscription plan

  Changing a subscription plan requires the following
  information be provided:

  * A Subscription or the definition of the current plan

  * The definition of the new plan

  * The strategy for changing the plan which is either:

    * to have the effective date of the new plan be after
      the current interval of the current plan

    * To change the plan immediately in which case there will
      be a credit on the current plan which needs to be applied
      to the new plan.

  See `Money.Subscription.change_plan/3`

  ### When the new plan is effective at the end of the current billing period

  The first strategy simply finishes the current billing period before
  the new plan is introduced and therefore no proration is required.
  This is the default strategy.

  ### When the new plan is effective immediately

  If the new plan is to be effective immediately then any credit
  balance remaining on the old plan needs to be applied to the
  new plan.  There are two options of applying the credit:

  1. Reduce the billing amount of the first period of the new plan
     be the amount of the credit left on the old plan. This means
     that the billing amount for the first period of the new plan
     will be different (less) than the billing amount for subsequent
     periods on the new plan.

  2. Extend the first period of the new plan by the interval amount
     that can be funded by the credit amount left on the old plan. In
     the situation where the credit amount does not fully fund an integral
     interval the additional interval can be truncated or rounded up to the next
     integral period.

  ### Plan definition

  This module, and `Money` in general, does not provide a full
  billing or subscription solution - its focus is to support a reliable
  means of calculating the accounting outcome of a plan change only.
  Therefore the plan definition required by `Money.Subscription` can be
  any `Map.t` that includes the following fields:

  * `interval` which defines the time interval for a plan. The value
    can be one of `day`, `week`, `month` or `year`.

  * `interval_count` which defines the number of `interval`s for the
    current plan interval.  This must be a positive integer.

  * `price` which is a `Money.t` representing the price of the plan
    to be paid each interval count.

  ### Billing in advance

  This module calculates all subscription changes on the basis
  that billing is done in advance.  This primarily affects the
  calculation of plan credit when a plan changes.  The assumption
  is that the period from the start of the current interval to
  the point of change has been consumed and therefore the credit
  is based upon that period of the plan that has not yet been
  consumed.

  If the calculation was based upon "payment in arrears" then
  the credit would actually be a debit since the part of the
  current period consumed has not yet been paid.

  """

  import Money, only: [is_digital_token: 1]

  alias Money.Subscription
  alias Money.Subscription.{Change, Plan}

  @intervals [:day, :week, :month, :year]
  @rounding_modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  @typedoc "An id that uniquely identifies a subscription"
  @type id :: term()

  @typedoc "A Money.Subscription type"
  @type t :: %__MODULE__{id: id(), plans: list({Change.t(), Plan.t()}), created_at: DateTime.t()}

  @doc """
  A `struct` defining a subscription

  * `:id` any term that uniquely identifies this subscription

  * `:plans` is a list of `{change, plan}` tuples that record the history
    of plans assigned to this subscription

  * `:created_at` records the `DateTime.t` when the subscription was created

  """
  defstruct id: nil,
            plans: [],
            created_at: nil

  @doc """
  Creates a new subscription.

  ### Arguments

  * `plan` is any `Money.Subscription.Plan.t` the defines the initial plan

  * `effective_date` is a `Date.t` that represents the effective
    date of the initial plan. This defines the start of the first interval

  * `options` is a keyword list of options

  ### Options

  * `:id` is any term that an application can use to uniquely identify
    this subscription.  It is not used in any function in this module.

  * `:created_at` is a `DateTime.t` that records the timestamp when
    the subscription was created.  The default is `DateTime.utc_now/0`

  ### Returns

  * `{:ok, Money.Subscription.t}` or

  * `{:error, {exception, message}}`. The exception is `Money.Subscription.PlanError`
    for a plan without a valid price, interval or interval count,
    `Money.Subscription.DateError` for an invalid effective date, and `ArgumentError`
    for options that are not a keyword list.

  ### Example

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-01], id: :customer_1)
      iex> subscription.id
      :customer_1

  """

  # @doc since: "2.3.0"

  @spec new(plan :: Plan.t(), effective_date :: Date.t(), Keyword.t()) ::
          {:ok, Subscription.t()} | {:error, {module(), String.t()}}

  def new(plan, effective_date, options \\ []) do
    with :ok <- check_priced_plan(plan),
         :ok <- check_date(effective_date, "effective date"),
         :ok <- check_options(options) do
      options = Keyword.merge(default_subscription_options(), options)
      {:ok, new_subscription(plan, effective_date, options)}
    end
  end

  @doc """
  Creates a new subscription or raises an exception.

  ### Arguments

  * `plan` is any `Money.Subscription.Plan.t` the defines the initial plan

  * `effective_date` is a `Date.t` that represents the effective
    date of the initial plan. This defines the start of the first interval

  * `:options` is a keyword list of options

  ### Options

  * `:id` is any term that an application can use to uniquely identify
    this subscription.  It is not used in any function in this module.

  * `:created_at` is a `DateTime.t` that records the timestamp when
    the subscription was created.  The default is `DateTime.utc_now/0`

  ### Returns

  * A `Money.Subscription.t` or

  * raises an exception

  ### Example

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> subscription = Money.Subscription.new!(plan, ~D[2026-01-01])
      iex> Money.Subscription.current_plan_start_date(subscription)
      ~D[2026-01-01]

  """
  @spec new!(plan :: Plan.t(), effective_date :: Date.t(), Keyword.t()) ::
          Subscription.t() | no_return()

  def new!(plan, effective_date, options \\ []) do
    case new(plan, effective_date, options) do
      {:ok, subscription} -> subscription
      {:error, {exception, message}} -> raise exception, message
    end
  end

  defp new_subscription(plan, effective_date, options) do
    next_interval_starts = next_interval_starts(plan, effective_date, options)
    first_billing_amount = plan.price

    changes = %Change{
      first_interval_starts: effective_date,
      next_interval_starts: next_interval_starts,
      first_billing_amount: first_billing_amount,
      credit_amount_applied: Money.zero(first_billing_amount),
      credit_amount: Money.zero(first_billing_amount),
      carry_forward: Money.zero(first_billing_amount)
    }

    __MODULE__
    |> struct(options)
    |> Map.put(:plans, [{changes, plan}])
  end

  defp default_subscription_options do
    [
      created_at: DateTime.utc_now()
    ]
  end

  @doc """
  Retrieve the plan that is currently in affect.

  The plan in affect is not necessarily the first
  plan in the list.  We may have upgraded plans to
  be in affect at some later time.

  ### Arguments

  * `subscription` is a `Money.Subscription.t` or any
    map that provides the field `:plans`

  * `options` is a keyword list of options.

  ### Options

  * `:today` is a `Date.t` that represents today.
    The default is `Date.utc_today/0`.

  ### Returns

  * the `{change, plan}` tuple of the plan currently in effect, or

  * `nil` if no plan has started yet.

  ### Example

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-01])
      iex> {:ok, new_plan} = Money.Subscription.Plan.new(Money.new(:USD, 200), :month)
      iex> subscription = Money.Subscription.change_plan!(subscription, new_plan, today: ~D[2026-02-15])
      iex> {_change, plan} = Money.Subscription.current_plan(subscription, today: ~D[2026-02-15])
      iex> plan.price
      Money.new(:USD, "100")

  """
  # @doc since: "2.3.0"
  @spec current_plan(Subscription.t() | map, Keyword.t()) ::
          Plan.t() | {Change.t(), Plan.t()} | nil

  def current_plan(subscription, options \\ [])

  def current_plan(%{plans: []}, _options) do
    nil
  end

  def current_plan(%{plans: [h | t]}, options) do
    if current_plan?(h, options) do
      h
    else
      current_plan(%{plans: t}, options)
    end
  end

  # Because we walk the list from most recent to oldest, the first
  # plan that has a start date less than or equal to the current
  # date is the one we want
  @spec current_plan?({Change.t(), Plan.t()}, Keyword.t()) :: boolean

  defp current_plan?({%Change{first_interval_starts: start_date}, _}, options) do
    today = Keyword.get(options, :today, Date.utc_today())
    Date.compare(start_date, today) in [:lt, :eq]
  end

  @doc """
  Returns a `boolean` indicating if there is a pending plan.

  A pending plan is one where the subscription has changed
  plans but the plan is not yet in effect.  There can only
  be one pending plan.

  ### Arguments

  * `:subscription` is any `Money.Subscription.t`

  * `:options` is a keyword list of options

  ### Options

  * `:today` is a `Date.t` that represents the effective
    date used to determine is there is a pending plan.
    The default is `Date.utc_today/1`.

  ### Returns

  * Either `true` or `false`

  ### Example

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-01])
      iex> {:ok, new_plan} = Money.Subscription.Plan.new(Money.new(:USD, 200), :month)
      iex> subscription = Money.Subscription.change_plan!(subscription, new_plan, today: ~D[2026-02-15])
      iex> Money.Subscription.plan_pending?(subscription, today: ~D[2026-02-15])
      true
      iex> Money.Subscription.plan_pending?(subscription, today: ~D[2026-03-01])
      false

  """

  # @doc since: "2.3.0"
  @spec plan_pending?(Subscription.t(), Keyword.t()) :: boolean()
  def plan_pending?(%{plans: [{changes, _plan} | _t]}, options \\ []) do
    today = options[:today] || Date.utc_today()
    Date.compare(changes.first_interval_starts, today) == :gt
  end

  @doc """
  Cancel a subscription's pending plan.

  A pending plan arise when a a `Subscription.change_plan/3` has
  been executed but the effective date is in the future.  Only
  one plan may be pending at any one time so that if
  `Subscription.change_plan/3` is attemtped a second time an
  error tuple will be returned.

  `Subscription.cancel_pending_plan/2`
  can be used to roll back the pending plan change.

  ### Arguments

  * `:subscription` is any `Money.Subscription.t`

  * `:options` is a `Keyword.t`

  ### Options

  * `:today` is a `Date.t` that represents today.
    The default is `Date.utc_today`

  ### Returns

  * An updated `Money.Subscription.t` which may or may not
  have had a pending plan.  If it did have a pending plan
  that plan is deleted.  If there was no pending plan then
  the subscription is returned unchanged.

  ### Example

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-01])
      iex> {:ok, new_plan} = Money.Subscription.Plan.new(Money.new(:USD, 200), :month)
      iex> subscription = Money.Subscription.change_plan!(subscription, new_plan, today: ~D[2026-02-15])
      iex> subscription = Money.Subscription.cancel_pending_plan(subscription, today: ~D[2026-02-15])
      iex> Money.Subscription.plan_pending?(subscription, today: ~D[2026-02-15])
      false

  """
  # @doc since: "2.3.0"
  @spec cancel_pending_plan(Subscription.t(), Keyword.t()) :: Subscription.t()
  def cancel_pending_plan(%{plans: [_plan | other_plans]} = subscription, options \\ []) do
    if plan_pending?(subscription, options) do
      %{subscription | plans: other_plans}
    else
      subscription
    end
  end

  @doc """
  Returns the start date of the current plan.

  ### Arguments

  * `subscription` is a `Money.Subscription.t` or any
    map that provides the field `:plans`

  ### Returns

  * The start `Date.t` of the current plan

  ### Example

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-01])
      iex> Money.Subscription.current_plan_start_date(subscription)
      ~D[2026-01-01]

  """
  # @doc since: "2.3.0"
  @spec current_plan_start_date(Subscription.t()) :: Date.t() | nil

  def current_plan_start_date(%{plans: _plans} = subscription) do
    case current_plan(subscription) do
      {changes, _plan} -> changes.first_interval_starts
      nil -> nil
    end
  end

  @doc """
  Returns the first date of the current interval of a plan.

  ### Arguments

  * `:subscription_or_changeset` is any`Money.Subscription.t` or
    a `{Change.t, Plan.t}` tuple

  * `:options` is a keyword list of options

  ### Options

  * `:today` is a `Date.t` that represents today.
    The default is `Date.utc_today`

  * `:first_interval_started` is the `Date.t` whose day of the month
    is the billing day, when given a `{Change.t, Plan.t}` tuple. The
    default is the day the change records. It is always taken from the
    history of a subscription.

  ### Returns

  * The `Date.t` that is the first date of the current interval. A plan
    that starts on the 31st has intervals that start on the last day of
    a shorter month and on the 31st of a longer one. An interval extended
    by days of credit is one interval, and the later ones start from the
    day after it, or

  * `{:error, {exception, message}}` if no plan has started, or the plan
    has no valid interval or a count of intervals that is not positive.

  ### Examples

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-01])
      iex> Money.Subscription.current_interval_start_date(subscription, today: ~D[2026-02-15])
      ~D[2026-02-01]

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-31])
      iex> Money.Subscription.current_interval_start_date(subscription, today: ~D[2026-03-01])
      ~D[2026-02-28]
      iex> Money.Subscription.current_interval_start_date(subscription, today: ~D[2026-04-01])
      ~D[2026-03-31]

  """
  # @doc since: "2.3.0"
  @spec current_interval_start_date(Subscription.t() | {Change.t(), Plan.t()} | map(), Keyword.t()) ::
          Date.t() | {:error, {module(), String.t()}}

  def current_interval_start_date(subscription_or_changeset, options \\ [])

  def current_interval_start_date(%{plans: plans}, options) do
    options = Keyword.put_new(options, :today, Date.utc_today())

    case Enum.drop_while(plans, &(not current_plan?(&1, options))) do
      [changeset | _older] = started_plans ->
        anchor = billing_anchor(started_plans, options[:today])
        options = Keyword.put(options, :first_interval_started, anchor)
        current_interval_start_date(changeset, options)

      [] ->
        no_current_plan_error()
    end
  end

  def current_interval_start_date({%Change{} = change, plan} = changeset, options) do
    options = Keyword.put_new(options, :today, Date.utc_today())
    anchor = billing_anchor([changeset], options[:today])
    options = Keyword.put_new(options, :first_interval_started, anchor)

    with :ok <- check_plan(plan) do
      plan_interval_start_date(change, plan, options)
    end
  end

  # The first interval of a change that applied days of credit ends when
  # the change says, and the later ones follow from there.
  defp plan_interval_start_date(change, plan, options) do
    if extended_interval?(change, options[:today]) do
      change.first_interval_starts
    else
      interval_start_date(plan, regular_intervals_start(change, options[:today]), options)
    end
  end

  # Whether `date` is in a first interval extended by days of credit.
  defp extended_interval?(change, date) do
    credit_days?(change) and
      compare_range(date, change.first_interval_starts, change.next_interval_starts) == :between
  end

  # The date from which the intervals up to `date` have the plan's length.
  defp regular_intervals_start(change, date) do
    if credit_days?(change) and Date.compare(date, change.next_interval_starts) != :lt do
      change.next_interval_starts
    else
      change.first_interval_starts
    end
  end

  defp credit_days?(%Change{credit_days_applied: days, next_interval_starts: %{}})
       when is_integer(days) and days > 0 do
    true
  end

  defp credit_days?(_change) do
    false
  end

  # Steps from interval to interval until the one that has today in it.
  # The anchor in `:first_interval_started` stays the same at every step,
  # so a month shorter than the billing day does not move it. The plan is
  # one `check_plan/1` accepts: an interval of no days would never end.
  defp interval_start_date(plan, start_date, options) do
    next_interval_starts = next_interval_starts(plan, start_date, options)

    case compare_range(options[:today], start_date, next_interval_starts) do
      :between ->
        start_date

      :less ->
        interval_start_date(plan, next_interval_starts, options)

      :greater ->
        {:error,
         {Money.Subscription.NoCurrentPlan, "The plan is not current for #{inspect(start_date)}"}}
    end
  end

  # The date whose day of the month is the billing day, on `date`, of the
  # first of `plans`, which are in order from the latest to the oldest. Days
  # of credit move it to the day the extended interval ends.
  defp billing_anchor([{change, _plan} | older], date) do
    regular_intervals_start = regular_intervals_start(change, date)

    if regular_intervals_start == change.first_interval_starts do
      starting_anchor(change, older)
    else
      regular_intervals_start
    end
  end

  # The anchor of a plan when it starts. One that starts on a billing day of
  # the plan before it has the same anchor, and one that follows an invalid
  # plan has its own.
  defp starting_anchor(change, []) do
    change_anchor(change)
  end

  defp starting_anchor(change, [{older_change, older_plan} | _rest] = older) do
    started = change.first_interval_starts
    anchor = billing_anchor(older, started)
    options = [today: started, first_interval_started: anchor]

    billing_day =
      with :ok <- check_plan(older_plan) do
        plan_interval_start_date(older_change, older_plan, options)
      end

    keep_anchor(billing_day, older_plan, started, anchor)
  end

  # A change that starts on the last day of a short month records the
  # billing day in the start of its next interval, unless that has been
  # moved by days of credit.
  defp change_anchor(%Change{
         first_interval_starts: %{day: first_day},
         next_interval_starts: %{day: next_day} = next_interval_starts,
         credit_days_applied: 0
       })
       when next_day > first_day do
    next_interval_starts
  end

  defp change_anchor(%Change{first_interval_starts: first_interval_starts}) do
    first_interval_starts
  end

  # The anchor of a plan that starts on `started`: that of the plan before
  # it when `started` is one of its billing days, as `billing_day` says, and
  # otherwise `started` itself. A plan of days or weeks has no billing day
  # of the month to keep.
  defp keep_anchor(%{} = billing_day, %{interval: interval}, started, anchor)
       when interval in [:month, :year] do
    if Date.compare(billing_day, started) == :eq do
      anchor
    else
      started
    end
  end

  defp keep_anchor(_billing_day, _plan, started, _anchor) do
    started
  end

  defp compare_range(date, current, next) do
    cond do
      Date.compare(date, current) in [:gt, :eq] and Date.compare(date, next) == :lt ->
        :between

      Date.compare(current, date) == :lt ->
        :less

      Date.compare(next, date) == :gt ->
        :greater
    end
  end

  @doc """
  Returns the latest plan for a subscription.

  The latest plan may not be in affect since
  its start date may be in the future.

  ### Arguments

  * `subscription` is a `Money.Subscription.t` or any
    map that provides the field `:plans`

  ### Returns

  * the `{change, plan}` tuple of the most recent plan, whether or not
    it is in effect yet.

  ### Example

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-01])
      iex> {:ok, new_plan} = Money.Subscription.Plan.new(Money.new(:USD, 200), :month)
      iex> subscription = Money.Subscription.change_plan!(subscription, new_plan, today: ~D[2026-02-15])
      iex> {_change, plan} = Money.Subscription.latest_plan(subscription)
      iex> plan.price
      Money.new(:USD, "200")

  """
  # @doc since: "2.3.0"
  @spec latest_plan(Subscription.t() | map()) :: {Change.t(), Plan.t()}
  def latest_plan(%{plans: [h | _t]}) do
    h
  end

  @doc """
  Change plan from the current plan to a new plan.

  ### Arguments

  * `subscription_or_plan` is either a `Money.Subscription.t` or `Money.Subscription.Plan.t`
    or a map with the same fields. Give the subscription where an earlier change may have
    applied days of credit, since a plan alone does not say that its interval was extended

  * `new_plan` is a `Money.Subscription.Plan.t` or a map with at least the fields
    `interval`, `interval_count` and `price`

  * `options` is a keyword list of options that define how the change is to be made

  ### Options

  * `:effective` defines when the new plan comes into effect.  The values are `:immediately`,
    a `Date.t` or `:next_period`.  The default is `:next_period`.  Note that the date
    applied in the case of `:immediately` is the option `:today`. The date must be in the
    current interval, or be the day the next interval starts, which is the same as
    `:next_period`.

  * `:current_interval_started` is the `Date.t`, or other map with the fields `year`, `month`,
    `day` and `calendar`, on which the current interval started. It is required when
    `subscription_or_plan` is a plan, and is taken from a subscription.

  * `:today` is the date applied when `:effective` is `:immediately`, and the date on which
    a subscription's current interval is found. The default is `Date.utc_today/0`.

  * `:prorate` which determines how to prorate the current plan into the new plan.  The
    options are `:price` which will reduce the price of the first period of the new plan
    by the credit amount left on the old plan (this is the default). Or `:period` in which
    case the first period of the new plan is extended by the `interval` amount of the new
    plan that the credit on the old plan will fund.

  * `:round` is the rounding mode for the credit amount and, when prorating the `:period`,
    for the number of days it funds. Each is rounded once, from its exact value. Valid values
    are `:down`, `:half_up`, `:half_even`, `:ceiling`, `:floor`, `:half_down`, `:up`.  The
    default is `:up`.

  * `:first_interval_started` determines the anchor day for monthly and yearly billing.
    For example if a monthly plan starts on January 31st then the next period will start
    on February 28th (or 29th).  The period following that should, however, be March 31st.
    If `subscription_or_plan` is a `Money.Subscription.t` then the `:first_interval_started`
    is automatically populated from the subscription. The new plan keeps the anchor day
    when it starts on a billing day of the current plan, and otherwise is billed on the day
    it starts. The default is `:current_interval_started`.

  ### Returns

  A `Money.Subscription.Change.t` with the following elements:

  * `:first_interval_starts` which is the start date of the first interval for the new
    plan

  * `:first_billing_amount` is the amount to be billed, net of any credit, at
    the `:first_interval_starts`

  * `:next_interval_starts` is the start date of the next interval after the `
    first interval `including any `credit_days_applied`

  * `:credit_amount` is the amount of unconsumed credit of the current plan: its price
    multiplied by the days remaining and divided by the days in the current interval. When
    the current interval of a subscription is the first after a change with `prorate: :period`,
    the credit of that change is added to the price and the days are those of the whole
    extended interval, so a second change loses none of it.

  * `:credit_amount_applied` is the amount of credit applied to the new plan. If
    the `:prorate` option is `:price` (the default) then `:first_billing_amount`
    is the plan `:price` reduced by the `:credit_amount_applied`. If the `:prorate`
    option is `:period` then the `:first_billing_amount` is the plan `price` and
    the `:next_interval_date` is extended by the `:credit_days_applied`
    instead.

  * `:credit_days_applied` is the number of days credit applied to the first
    interval by adding days to the `:first_interval_starts` date.

  * `:credit_period_ends` is the date on which any applied credit is consumed or `nil`
    if no days of credit are applied

  * `:carry_forward` is any amount of credit carried forward to a subsequent period.
    If non-zero, this amount is a negative `Money.t`. It is non-zero when the credit
    amount for the current plan is greater than the `:price` of the new plan.  In
    this case the `:first_billing_amount` is zero.

  ### Returns

  * `{:ok, change}` when given a plan, or

  * `{:ok, updated_subscription}` when given a subscription, or

  * `{:error, {exception, message}}`. The exception is `ArgumentError` for plans in
    different currencies and for a missing or invalid option,
    `Money.Subscription.DateError` for an invalid date and for an effective date outside
    the current interval, and `Money.Subscription.PlanError` for a plan or subscription that is not valid and for
    a credit prorated as a `:period` of a new plan with a price of zero, since no number
    of free days uses it up.

  ### Examples

      # Change at end of the current period so no proration
      iex> current = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month, 1)
      iex> new = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month, 3)
      iex> Money.Subscription.change_plan current, new, current_interval_started: ~D[2018-01-01]
      {:ok, %Money.Subscription.Change{
        carry_forward: Money.zero(:USD),
        credit_amount: Money.zero(:USD),
        credit_amount_applied: Money.zero(:USD),
        credit_days_applied: 0,
        credit_period_ends: nil,
        next_interval_starts: ~D[2018-05-01],
        first_billing_amount: Money.new(:USD, 10),
        first_interval_starts: ~D[2018-02-01]
      }}

      # Change during the current plan generates a credit amount
      iex> current = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month, 1)
      iex> new = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month, 3)
      iex> Money.Subscription.change_plan current, new, current_interval_started: ~D[2018-01-01], effective: ~D[2018-01-15]
      {:ok, %Money.Subscription.Change{
        carry_forward: Money.zero(:USD),
        credit_amount: Money.new(:USD, "5.49"),
        credit_amount_applied: Money.new(:USD, "5.49"),
        credit_days_applied: 0,
        credit_period_ends: nil,
        next_interval_starts: ~D[2018-04-15],
        first_billing_amount: Money.new(:USD, "4.51"),
        first_interval_starts: ~D[2018-01-15]
      }}

      # Change during the current plan generates a credit period
      iex> current = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month, 1)
      iex> new = Money.Subscription.Plan.new!(Money.new(:USD, 10), :month, 3)
      iex> Money.Subscription.change_plan current, new, current_interval_started: ~D[2018-01-01], effective: ~D[2018-01-15], prorate: :period
      {:ok, %Money.Subscription.Change{
        carry_forward: Money.zero(:USD),
        credit_amount: Money.new(:USD, "5.49"),
        credit_amount_applied: Money.zero(:USD),
        credit_days_applied: 50,
        credit_period_ends: ~D[2018-03-05],
        next_interval_starts: ~D[2018-06-04],
        first_billing_amount: Money.new(:USD, 10),
        first_interval_starts: ~D[2018-01-15]
      }}

  """
  # @doc since: "2.3.0"
  @spec change_plan(
          subscription_or_plan :: Subscription.t() | Plan.t(),
          new_plan :: Plan.t(),
          options :: Keyword.t()
        ) :: {:ok, Change.t() | Subscription.t()} | {:error, {module(), String.t()}}

  def change_plan(subscription_or_plan, new_plan, options \\ [])

  def change_plan(%{plans: plans} = subscription, new_plan, options) do
    with {:ok, current_plan} <- latest_valid_plan(subscription),
         :ok <- check_plans(current_plan, new_plan),
         {:ok, options} <- change_plan_options(options),
         :ok <- check_date(options[:today], ":today date"),
         :ok <- check_not_pending(subscription, options),
         {:ok, current, options} <- subscription_interval(subscription, options),
         {:ok, changes} <- change_plan(current, new_plan, options[:effective], options) do
      {:ok, %{subscription | plans: [{changes, new_plan} | plans]}}
    end
  end

  def change_plan(current_plan, new_plan, options) do
    with :ok <- check_plans(current_plan, new_plan),
         {:ok, options} <- change_plan_options(options),
         {:ok, options} <- interval_options(options) do
      current = current_interval(current_plan, options)
      change_plan(current, new_plan, options[:effective], options)
    end
  end

  @doc """
  Change plan from the current plan to a new plan.

  ### Arguments

  * See `Money.Subscription.change_plan/3` for the description
    of the arguments.

  ### Options

  The options are those of `Money.Subscription.change_plan/3`.

  ### Returns

  * a `t:Money.Subscription.Change.t/0` or an updated
    `t:Money.Subscription.t/0`, or

  * raises an exception on error.

  ### Example

      iex> {:ok, plan} = Money.Subscription.Plan.new(Money.new(:USD, 100), :month)
      iex> {:ok, subscription} = Money.Subscription.new(plan, ~D[2026-01-01])
      iex> {:ok, new_plan} = Money.Subscription.Plan.new(Money.new(:USD, 200), :month)
      iex> subscription = Money.Subscription.change_plan!(subscription, new_plan, today: ~D[2026-02-15])
      iex> {change, _plan} = Money.Subscription.latest_plan(subscription)
      iex> change.first_interval_starts
      ~D[2026-03-01]

  """
  # @doc since: "2.3.0"
  @spec change_plan!(
          subscription_or_plan :: t() | Plan.t(),
          new_plan :: Plan.t(),
          options :: Keyword.t()
        ) :: Change.t() | t() | no_return()

  def change_plan!(subscription_or_plan, new_plan, options \\ []) do
    case change_plan(subscription_or_plan, new_plan, options) do
      {:ok, changeset} -> changeset
      {:error, {exception, message}} -> raise exception, message
    end
  end

  defp check_not_pending(subscription, options) do
    if plan_pending?(subscription, options) do
      {:error,
       {Money.Subscription.PlanPending, "Can't change plan when a new plan is already pending"}}
    else
      :ok
    end
  end

  # The current interval of a subscription, and the options for changing the
  # plan within it.
  defp subscription_interval(%{plans: [{change, plan} | _older] = plans} = subscription, options) do
    started = current_interval_start_date(subscription, options)

    options =
      options
      |> Keyword.put(:first_interval_started, billing_anchor(plans, started))
      |> Keyword.put(:current_interval_started, started)

    current = current_interval(plan, options)

    if started == change.first_interval_starts do
      with {:ok, current} <- first_interval(change, current) do
        {:ok, current, options}
      end
    else
      {:ok, current, options}
    end
  end

  # The first interval after a change prorated as a `:period` was paid for
  # with the price of the plan and the credit, so its days have the value of
  # both, even when the credit was rounded to no days.
  defp first_interval(change, current) do
    current = extend_interval(change, current)

    if period_credit?(change) do
      with {:ok, value} <- Money.add(current.value, change.credit_amount) do
        {:ok, %{current | value: value}}
      end
    else
      {:ok, current}
    end
  end

  defp extend_interval(%{next_interval_starts: ends} = change, current) do
    if credit_days?(change) do
      %{current | ends: ends, next_anchor: ends}
    else
      current
    end
  end

  # Whether the credit of a change was given as days. A credit given as a
  # price is either applied to the first bill or carried forward.
  defp period_credit?(%Change{
         credit_days_applied: 0,
         credit_amount: %Money{},
         credit_amount_applied: %Money{} = applied,
         carry_forward: %Money{} = carried
       }) do
    Money.zero?(applied) and Money.zero?(carried)
  end

  defp period_credit?(change) do
    credit_days?(change)
  end

  # The interval that started at `:current_interval_started`: the value paid
  # for its days, when it ends, and the anchor of the intervals after it.
  defp current_interval(%{price: price} = plan, options) do
    started = options[:current_interval_started]

    %{
      plan: plan,
      value: price,
      started: started,
      ends: next_interval_starts(plan, started, options),
      next_anchor: options[:first_interval_started]
    }
  end

  # Change the plan at the end of the current plan interval.  This requires
  # no proration and is therefore the easiest to calculate.
  defp change_plan(current, new_plan, :next_period, options) do
    price = Map.get(new_plan, :price)
    new_options = new_plan_options(current, current.ends, options)
    zero = Money.zero(price.currency)

    {:ok,
     %Change{
       first_billing_amount: price,
       first_interval_starts: current.ends,
       next_interval_starts: next_interval_starts(new_plan, current.ends, new_options),
       credit_amount_applied: zero,
       credit_amount: zero,
       credit_days_applied: 0,
       credit_period_ends: nil,
       carry_forward: zero
     }}
  end

  defp change_plan(current, new_plan, :immediately, options) do
    change_plan(current, new_plan, options[:today], options)
  end

  defp change_plan(current, new_plan, effective_date, options) do
    # Rounding the credit returns an error tuple when the plan's currency
    # cannot be resolved (for example a runtime-registered custom currency
    # that is no longer in the store), and prorating one when the credit
    # cannot be applied. Either is returned as it is.
    with :ok <- check_within_interval(current, effective_date),
         unused = unused_interval(current, effective_date),
         {:ok, credit} <- plan_credit(unused, options) do
      new_options = new_plan_options(current, effective_date, options)
      prorate(new_plan, unused, credit, effective_date, options[:prorate], new_options)
    end
  end

  # A change takes effect from the first day of the current interval to the
  # day the next one starts, when no credit is left, as for `:next_period`.
  # Outside them the credit would be more than was paid, or negative.
  defp check_within_interval(%{started: started, ends: ends}, effective_date) do
    if Date.compare(effective_date, started) == :lt or Date.compare(effective_date, ends) == :gt do
      {:error,
       {Subscription.DateError,
        "The effective date #{inspect(effective_date)} is outside the current interval, " <>
          "which starts on #{inspect(started)} and is followed by the next on #{inspect(ends)}."}}
    else
      :ok
    end
  end

  # The options for the intervals of a new plan that starts on `started`,
  # with its own anchor.
  defp new_plan_options(current, started, options) do
    {billing_day, anchor} =
      if Date.compare(started, current.started) == :eq do
        {current.started, options[:first_interval_started]}
      else
        {current.ends, current.next_anchor}
      end

    anchor = keep_anchor(billing_day, current.plan, started, anchor)
    Keyword.put(options, :first_interval_started, anchor)
  end

  # The value of the current interval, the days it has and the days left in
  # it. The days are those the value paid for.
  defp unused_interval(%{value: value, started: started, ends: ends}, effective_date) do
    %{
      price: value,
      days: Date.diff(ends, started),
      days_remaining: Date.diff(ends, effective_date)
    }
  end

  # Reduce the price of the first interval of the new plan by the
  # credit amount on the current plan
  defp prorate(plan, _current, credit_amount, effective_date, :price, options) do
    with {:ok, price} <- Money.sub(Map.get(plan, :price), credit_amount),
         %Money{} = prorate_price <- Money.round(price, rounding_mode: options[:round]) do
      {:ok, build_price_prorate(plan, prorate_price, credit_amount, effective_date, options)}
    end
  end

  # Extend the first interval of the new plan by the days that the credit
  # on the current plan will fund
  defp prorate(plan, current, credit_amount, effective_date, :period, options) do
    with {:ok, days_credit} <- credit_days(plan, current, effective_date, options) do
      next_interval_starts =
        plan
        |> next_interval_starts(effective_date, options)
        |> Date.add(days_credit)

      {:ok,
       %Change{
         first_interval_starts: effective_date,
         first_billing_amount: Map.get(plan, :price),
         next_interval_starts: next_interval_starts,
         credit_amount: credit_amount,
         credit_amount_applied: zero(plan),
         credit_days_applied: days_credit,
         credit_period_ends: credit_period_ends(effective_date, days_credit),
         carry_forward: zero(plan)
       }}
    end
  end

  # No days of credit, so there is no period for them to end.
  defp credit_period_ends(_effective_date, 0) do
    nil
  end

  defp credit_period_ends(effective_date, days_credit) do
    Date.add(effective_date, days_credit - 1)
  end

  defp build_price_prorate(plan, prorate_price, credit_amount, effective_date, options) do
    zero = zero(plan)

    {first_billing_amount, carry_forward} =
      if Money.compare(prorate_price, zero) == :lt do
        {zero, prorate_price}
      else
        {prorate_price, zero}
      end

    %Change{
      first_interval_starts: effective_date,
      first_billing_amount: first_billing_amount,
      next_interval_starts: next_interval_starts(plan, effective_date, options),
      credit_amount: credit_amount,
      credit_amount_applied: Money.add!(credit_amount, carry_forward),
      credit_days_applied: 0,
      credit_period_ends: nil,
      carry_forward: carry_forward
    }
  end

  # The value of the days left in the current interval, rounded once from
  # its exact value. A digital token has no rounding, so its credit is a
  # quotient of 34 digits.
  defp plan_credit(%{price: %Money{currency: token} = price} = current, _options)
       when is_digital_token(token) do
    with {:ok, value} <- Money.mult(price, current.days_remaining) do
      Money.div(value, current.days)
    end
  end

  defp plan_credit(%{price: %Money{currency: code} = price} = current, options) do
    with {:ok, terms} <- rounding_terms(price, rounding_mode: options[:round]),
         {:ok, amount} <- credit_amount(current, terms) do
      {:ok, %Money{currency: code, amount: amount}}
    end
  end

  # Rounding the price checks the currency, the amount and the rounding
  # mode, with the messages of `Money.round/2`.
  defp rounding_terms(price, options) do
    with %Money{currency: code} <- Money.round(price, options),
         {:ok, currency} <- Money.Currency.currency_for_code(code),
         {:ok, {digits, increment}} <- Localize.Currency.rounding_terms(currency) do
      {:ok, {digits, increment, options[:rounding_mode]}}
    end
  end

  defp credit_amount(%{price: price} = current, {digits, increment, rounding_mode}) do
    price.amount
    |> Money.Proration.credit(
      current.days_remaining,
      current.days,
      digits,
      increment,
      rounding_mode
    )
    |> proration_result(price)
  end

  # The days of the new plan that the days left in the current interval
  # pay for, from their exact value rather than the rounded credit.
  defp credit_days(%{price: new_price} = plan, %{price: price} = current, effective_date, options) do
    price.amount
    |> Money.Proration.credit_days(
      current.days_remaining,
      current.days,
      new_price.amount,
      plan_days(plan, effective_date, options),
      options[:round]
    )
    |> proration_result(price)
  end

  defp proration_result({:ok, result}, _price) do
    {:ok, result}
  end

  defp proration_result({:error, :zero_price}, _price) do
    {:error,
     {Money.Subscription.PlanError,
      "Cannot apply a credit as days of a plan with a price of zero. Use `prorate: :price`"}}
  end

  defp proration_result({:error, _reason}, price) do
    {:error,
     {Money.Subscription.PlanError, "Cannot prorate a plan with the price #{inspect(price)}"}}
  end

  @doc """
  Returns number of days in a plan interval.

  ### Arguments

  * `plan` is any `Money.Subscription.Plan.t`

  * `current_interval_started` is any `Date.t`

  * `options` is a keyword list of options

  ### Options

  * `:first_interval_started` is the `Date.t` whose day of the month is
    the billing day. A monthly plan that started on January 31st has an
    interval from February 28th to March 31st, and one that started on
    January 28th an interval from February 28th to March 28th. The default
    is the day of `current_interval_started`.

  ### Returns

  The number of days in a plan interval.

  ### Examples

      iex> plan = Money.Subscription.Plan.new! Money.new!(:USD, 100), :month, 1
      iex> Money.Subscription.plan_days plan, ~D[2018-01-01]
      31
      iex> Money.Subscription.plan_days plan, ~D[2018-02-01]
      28
      iex> Money.Subscription.plan_days plan, ~D[2018-04-01]
      30

  """
  # @doc since: "2.3.0"
  @spec plan_days(Plan.t(), Date.t(), Keyword.t()) :: integer()
  def plan_days(plan, current_interval_started, options \\ []) do
    plan
    |> next_interval_starts(current_interval_started, options)
    |> Date.diff(current_interval_started)
  end

  @doc """
  Returns number of days remaining in a plan interval.

  ### Arguments

  * `plan` is any `Money.Subscription.Plan.t`

  * `current_interval_started` is a `Date.t`

  * `effective_date` is a `Date.t` after the
    `current_interval_started` and before the end of
    the `plan_days`

  * `options` is a keyword list of options

  ### Options

  * `:first_interval_started` is the `Date.t` whose day of the month is
    the billing day. A monthly plan that started on January 31st has an
    interval from February 28th to March 31st, and one that started on
    January 28th an interval from February 28th to March 28th. The default
    is the day of `current_interval_started`.

  ### Returns

  The number of days remaining in a plan interval

  ### Examples

      iex> plan = Money.Subscription.Plan.new! Money.new!(:USD, 100), :month, 1
      iex> Money.Subscription.days_remaining plan, ~D[2018-01-01], ~D[2018-01-02]
      30
      iex> Money.Subscription.days_remaining plan, ~D[2018-02-01], ~D[2018-02-02]
      27

  """
  # @doc since: "2.3.0"
  @spec days_remaining(Plan.t(), Date.t(), Date.t(), Keyword.t()) :: integer
  def days_remaining(plan, current_interval_started, effective_date, options \\ []) do
    plan
    |> next_interval_starts(current_interval_started, options)
    |> Date.diff(effective_date)
  end

  @doc """
  Returns the next interval start date for a plan.

  ### Arguments

  * `plan` is any `Money.Subscription.Plan.t`

  * `:current_interval_started` is the `Date.t` that
    represents the start of the current interval

  * `options` is a keyword list of options

  ### Options

  * `:first_interval_started` is the `Date.t` whose day of the month is
    the billing day. A monthly plan that started on January 31st has an
    interval from February 28th to March 31st, and one that started on
    January 28th an interval from February 28th to March 28th. The default
    is the day of `current_interval_started`.

  ### Returns

  The next interval start date as a `Date.t`.

  ### Examples

      iex> plan = Money.Subscription.Plan.new!(Money.new!(:USD, 100), :month)
      iex> Money.Subscription.next_interval_starts(plan, ~D[2018-03-01])
      ~D[2018-04-01]

      iex> plan = Money.Subscription.Plan.new!(Money.new!(:USD, 100), :day, 30)
      iex> Money.Subscription.next_interval_starts(plan, ~D[2018-02-01])
      ~D[2018-03-03]

      iex> plan = Money.Subscription.Plan.new!(Money.new!(:USD, 100), :month)
      iex> Money.Subscription.next_interval_starts(plan, ~D[2018-02-28])
      ~D[2018-03-28]
      iex> Money.Subscription.next_interval_starts(plan, ~D[2018-02-28], first_interval_started: ~D[2018-01-31])
      ~D[2018-03-31]

      iex> plan = Money.Subscription.Plan.new!(Money.new!(:USD, 100), :year)
      iex> Money.Subscription.next_interval_starts(plan, ~D[2024-02-29])
      ~D[2025-02-28]

  """
  # @doc since: "2.3.0"
  @spec next_interval_starts(Plan.t(), Date.t(), Keyword.t()) :: Date.t()
  def next_interval_starts(plan, current_interval_started, options \\ [])

  def next_interval_starts(
        %{interval: :day, interval_count: count},
        %{
          year: _year,
          month: _month,
          day: _day,
          calendar: _calendar
        } = current_interval_started,
        _options
      ) do
    Date.add(current_interval_started, count)
  end

  def next_interval_starts(
        %{interval: :week, interval_count: count},
        current_interval_started,
        options
      ) do
    next_interval_starts(
      %Plan{interval: :day, interval_count: count * 7},
      current_interval_started,
      options
    )
  end

  def next_interval_starts(
        %{interval: :month, interval_count: _count} = plan,
        %{year: _year, month: _month, day: _day, calendar: calendar} = current_interval_started,
        options
      ) do
    {year, month} = add_months(plan, current_interval_started, options)
    billing_day = billing_day(current_interval_started, options)
    day = min(billing_day, calendar.days_in_month(year, month))

    {:ok, next_interval_starts} = Date.new(year, month, day, calendar)
    next_interval_starts
  end

  def next_interval_starts(
        %{interval: :year, interval_count: count},
        %{year: year, month: month, day: _day, calendar: calendar} = current_interval_started,
        options
      ) do
    year = year + count
    month = min(month, months_in_year(%{current_interval_started | year: year}))
    billing_day = billing_day(current_interval_started, options)
    day = min(billing_day, calendar.days_in_month(year, month))

    %{current_interval_started | year: year, month: month, day: day}
  end

  ## Helpers

  # A plan may be any map, so its interval is checked wherever one is given.
  defp check_plan(%{interval: interval, interval_count: count})
       when interval in @intervals and is_integer(count) and count > 0 do
    :ok
  end

  defp check_plan(plan) do
    plan_error(plan)
  end

  # The plans of a change: each has a price that can be prorated, and both
  # are in one currency.
  defp check_plans(current_plan, new_plan) do
    with :ok <- check_priced_plan(current_plan),
         :ok <- check_priced_plan(new_plan) do
      check_currencies(current_plan.price, new_plan.price)
    end
  end

  # The coefficient is an atom for an infinite amount and for NaN.
  defp check_priced_plan(%{price: %Money{amount: %Decimal{coef: coef}}} = plan)
       when is_integer(coef) do
    check_plan(plan)
  end

  defp check_priced_plan(plan) do
    plan_error(plan)
  end

  defp check_currencies(%Money{currency: currency}, %Money{currency: currency}) do
    :ok
  end

  defp check_currencies(%Money{currency: current_currency}, %Money{currency: new_currency}) do
    {:error,
     {ArgumentError,
      "Cannot change between plans with different currencies. " <>
        "Received #{inspect(current_currency)} and #{inspect(new_currency)}."}}
  end

  # The latest plan of a subscription whose changes can all be read, since
  # the billing day comes from the oldest of them.
  defp latest_valid_plan(%{plans: []}) do
    no_current_plan_error()
  end

  defp latest_valid_plan(%{plans: plans} = subscription) do
    if valid_changes?(plans) do
      {_change, plan} = hd(plans)
      {:ok, plan}
    else
      {:error, {Subscription.PlanError, "The subscription #{inspect(subscription)} is invalid."}}
    end
  end

  defp valid_changes?([]) do
    true
  end

  defp valid_changes?([{%Change{} = change, _plan} | older]) do
    valid_date?(change.first_interval_starts) and
      (is_nil(change.next_interval_starts) or valid_date?(change.next_interval_starts)) and
      valid_credit?(change.credit_amount) and
      valid_credit?(change.credit_amount_applied) and
      valid_credit?(change.carry_forward) and
      valid_changes?(older)
  end

  defp valid_changes?(_plans) do
    false
  end

  # A change that an application built or stored may leave these out.
  defp valid_credit?(nil) do
    true
  end

  defp valid_credit?(%Money{amount: %Decimal{coef: coef}}) do
    is_integer(coef)
  end

  defp valid_credit?(_credit) do
    false
  end

  defp no_current_plan_error do
    {:error, {Money.Subscription.NoCurrentPlan, "There is no current plan for the subscription"}}
  end

  defp plan_error(plan) do
    {:error, {Subscription.PlanError, "The plan #{inspect(plan)} is invalid."}}
  end

  # Advances `current_interval_started` by the plan's interval count in
  # months, rolling over year boundaries recursively. Returns the resulting
  # `{year, month}`; day-of-month clamping is done by the caller.
  defp add_months(
         %{interval_count: count} = plan,
         %{year: year, month: month} = current_interval_started,
         options
       ) do
    months_in_this_year = months_in_year(current_interval_started)

    if count + month <= months_in_this_year do
      {year, month + count}
    else
      months_left_this_year = months_in_this_year - month
      plan = %{plan | interval_count: count - months_left_this_year - 1}
      current_interval_started = %{current_interval_started | year: year + 1, month: 1}
      date = next_interval_starts(plan, current_interval_started, options)
      {Map.get(date, :year), Map.get(date, :month)}
    end
  end

  @default_months_in_year 12
  defp months_in_year(%{year: year, calendar: calendar}) do
    # `Code.ensure_loaded?/1` must precede `function_exported?/3`: the latter
    # returns `false` for a module that has not been loaded. `calendar` is a
    # runtime value taken from a date-like map, so a caller-supplied calendar
    # module may not yet be loaded; without forcing the load the check would
    # spuriously fall back to the default rather than call the calendar.
    if Code.ensure_loaded?(calendar) and function_exported?(calendar, :months_in_year, 1) do
      calendar.months_in_year(year)
    else
      @default_months_in_year
    end
  end

  # The options with their defaults. `:prorate`, `:round` and `:today` are checked
  # where the effective date uses them.
  defp change_plan_options(options) do
    with :ok <- check_options(options),
         options = Keyword.merge(default_options(), options),
         :ok <- check_effective(options[:effective], options) do
      {:ok, options}
    end
  end

  defp check_options(options) do
    if Keyword.keyword?(options) do
      :ok
    else
      {:error, {ArgumentError, "The options must be a keyword list. Found #{inspect(options)}"}}
    end
  end

  defp check_effective(nil, _options) do
    required_option_error(:effective)
  end

  defp check_effective(:next_period, _options) do
    :ok
  end

  defp check_effective(:immediately, options) do
    with :ok <- check_date(options[:today], ":today date") do
      check_proration(options[:prorate], options[:round])
    end
  end

  defp check_effective(effective_date, options) do
    with :ok <- check_date(effective_date, "effective date") do
      check_proration(options[:prorate], options[:round])
    end
  end

  defp check_proration(prorate, round)
       when prorate in [:price, :period] and round in @rounding_modes do
    :ok
  end

  defp check_proration(prorate, round) when prorate in [:price, :period] do
    {:error, {ArgumentError, "Invalid :rounding_mode. Found #{inspect(round)}"}}
  end

  defp check_proration(prorate, _round) do
    {:error,
     {ArgumentError,
      "Invalid :prorate. Valid values are :price and :period. Found #{inspect(prorate)}"}}
  end

  # The dates of the current interval, which only a plan needs as options:
  # those of a subscription come from its changes.
  defp interval_options(options) do
    started = options[:current_interval_started]
    options = Keyword.put_new(options, :first_interval_started, started)

    with :ok <- check_interval_started(started),
         :ok <- check_first_interval_started(options[:first_interval_started]) do
      {:ok, options}
    end
  end

  defp check_interval_started(nil) do
    required_option_error(:current_interval_started)
  end

  defp check_interval_started(started) do
    check_date(started, "start date of the current interval")
  end

  defp check_first_interval_started(nil) do
    :ok
  end

  defp check_first_interval_started(started) do
    check_date(started, "start date of the first interval")
  end

  defp required_option_error(option) do
    {:error, {ArgumentError, "change_plan requires the option #{inspect(option)}"}}
  end

  # A date that does not exist is shown as a map, since its own `inspect/1`
  # may raise.
  defp check_date(date, name) do
    if valid_date?(date) do
      :ok
    else
      shown = inspect(date, structs: false)
      {:error, {Subscription.DateError, "The #{name} #{shown} is invalid."}}
    end
  end

  # A date may be any map with the fields of one. The calendar is loaded
  # first, for the reason `months_in_year/1` gives.
  defp valid_date?(%{year: year, month: month, day: day, calendar: calendar})
       when is_integer(year) and is_integer(month) and is_integer(day) and is_atom(calendar) do
    Code.ensure_loaded?(calendar) and function_exported?(calendar, :valid_date?, 3) and
      calendar.valid_date?(year, month, day)
  end

  defp valid_date?(_date) do
    false
  end

  defp default_options do
    [effective: :next_period, prorate: :price, round: :up, today: Date.utc_today()]
  end

  defp zero(plan) do
    plan
    |> Map.get(:price)
    |> Map.get(:currency)
    |> Money.zero()
  end

  # The day of the month a plan is billed on: the anchor's day where the
  # interval starts on the last day of a month too short for it, and
  # otherwise the day the interval starts on.
  defp billing_day(%{year: year, month: month, day: day, calendar: calendar}, options) do
    case Keyword.get(options, :first_interval_started) do
      %{day: anchor_day} when anchor_day > day ->
        if day == calendar.days_in_month(year, month) do
          anchor_day
        else
          day
        end

      _no_later_anchor ->
        day
    end
  end
end
