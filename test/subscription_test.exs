defmodule MoneySubscriptionTest do
  use ExUnit.Case
  alias Money.Subscription
  alias Money.Subscription.Change
  alias Money.Subscription.Plan

  doctest Money.Subscription
  doctest Money.Subscription.Plan

  test "plan change at end of period has no credit and correct billing dates" do
    p1 = %{interval: :day, interval_count: 30, price: Money.new(:USD, 100)}
    p2 = %{interval: :day, interval_count: 30, price: Money.new(:USD, 200)}

    {:ok, changeset} =
      Money.Subscription.change_plan(p1, p2, current_interval_started: ~D[2018-03-01])

    assert changeset.first_billing_amount == Money.new(:USD, 200)
    assert changeset.first_interval_starts == ~D[2018-03-31]
    assert changeset.next_interval_starts == ~D[2018-04-30]
  end

  test "plan change on January 31th should preserve 31th even past february" do
    p1 = %{interval: :month, interval_count: 1, price: Money.new(:USD, 100)}
    p2 = %{interval: :month, interval_count: 1, price: Money.new(:USD, 200)}

    {:ok, changeset} =
      Money.Subscription.change_plan(
        p1,
        p2,
        current_interval_started: ~D[2018-01-30],
        first_interval_started: ~D[2017-12-31]
      )

    assert changeset.first_billing_amount == Money.new(:USD, 200)
    assert changeset.first_interval_starts == ~D[2018-02-28]
    assert changeset.next_interval_starts == ~D[2018-03-31]
  end

  test "plan change at 50% of period has no credit and correct billing dates" do
    p1 = %{interval: :day, interval_count: 30, price: Money.new(:USD, 100)}
    p2 = %{interval: :day, interval_count: 30, price: Money.new(:USD, 200)}

    {:ok, changeset} =
      Money.Subscription.change_plan(
        p1,
        p2,
        current_interval_started: ~D[2018-03-01],
        effective: ~D[2018-03-16]
      )

    assert changeset.first_billing_amount == Money.new(:USD, "150.00")
    assert changeset.first_interval_starts == ~D[2018-03-16]
    assert changeset.next_interval_starts == ~D[2018-04-15]
    assert changeset.credit_amount_applied == Money.new(:USD, "50.00")

    assert Money.compare!(
             Money.add!(changeset.credit_amount_applied, changeset.first_billing_amount),
             p2.price
           ) == :eq
  end

  test "should get days to add to subscription upgrade" do
    today = ~D[2018-02-14]

    old = %{
      price: Money.new(:CHF, Decimal.new(130)),
      interval: :month,
      interval_count: 3
    }

    new = %{
      price: Money.new(:CHF, Decimal.new(180)),
      interval: :month,
      interval_count: 6
    }

    # The interval from 1 January to 1 April has 90 days, 46 of them left:
    # 130 * 46 / 90 is 66.44…, which funds 66.8 days at 180 for 181 days.
    assert {:ok,
            %Change{
              carry_forward: Money.zero(:CHF),
              credit_amount: Money.new(:CHF, "66.45"),
              credit_amount_applied: Money.zero(:CHF),
              credit_days_applied: 67,
              credit_period_ends: ~D[2018-04-21],
              next_interval_starts: ~D[2018-10-20],
              first_billing_amount: new.price,
              first_interval_starts: today
            }} ==
             Money.Subscription.change_plan(
               old,
               new,
               current_interval_started: ~D[2018-01-01],
               effective: today,
               prorate: :period
             )
  end

  test "should get days to add to subscription upgrade when upgrading the same day" do
    today = ~D[2018-01-01]

    old = %{
      price: Money.new(:CHF, Decimal.new(130)),
      interval: :month,
      interval_count: 3
    }

    new = %{
      price: Money.new(:CHF, Decimal.new(180)),
      interval: :month,
      interval_count: 6
    }

    assert {:ok,
            %Change{
              carry_forward: Money.zero(:CHF),
              credit_amount: Money.new(:CHF, Decimal.new("130.00")),
              credit_amount_applied: Money.zero(:CHF),
              credit_days_applied: 131,
              credit_period_ends: ~D[2018-05-11],
              next_interval_starts: ~D[2018-11-09],
              first_billing_amount: new.price,
              first_interval_starts: today
            }} ==
             Money.Subscription.change_plan(
               old,
               new,
               current_interval_started: today,
               effective: today,
               prorate: :period
             )
  end

  test "should get at least 1 day when subscription upgrade is from a very low subscription to a very high one" do
    today = ~D[2018-01-14]

    old = Money.Subscription.Plan.new!(Money.new(:CHF, Decimal.new("0.5")), :month)
    new = Money.Subscription.Plan.new!(Money.new(:CHF, Decimal.new(1000)), :month, 36)

    assert {:ok,
            %Change{
              carry_forward: Money.zero(:CHF),
              credit_amount: Money.new(:CHF, "0.30"),
              credit_amount_applied: Money.zero(:CHF),
              credit_days_applied: 1,
              credit_period_ends: ~D[2018-01-14],
              next_interval_starts: ~D[2021-01-15],
              first_billing_amount: new.price,
              first_interval_starts: today
            }} ==
             Money.Subscription.change_plan(
               old,
               new,
               current_interval_started: ~D[2018-01-01],
               effective: today,
               prorate: :period
             )
  end

  test "that a carry forward is generated when credit is greater than price" do
    p1 = Plan.new!(Money.new(:USD, 1000), :day, 20)
    p2 = Plan.new!(Money.new(:USD, 10), :day, 10)

    changeset =
      Subscription.change_plan(
        p1,
        p2,
        current_interval_started: ~D[2018-01-01],
        effective: ~D[2018-01-05]
      )

    assert changeset ==
             {:ok,
              %Change{
                carry_forward: Money.new(:USD, "-790.00"),
                credit_amount: Money.new(:USD, "800.00"),
                credit_amount_applied: Money.new(:USD, "10.00"),
                credit_days_applied: 0,
                credit_period_ends: nil,
                next_interval_starts: ~D[2018-01-15],
                first_billing_amount: Money.zero(:USD),
                first_interval_starts: ~D[2018-01-05]
              }}
  end

  test "that month rollover works at end of month when next month is shorter" do
    assert Money.Subscription.next_interval_starts(
             %{interval: :month, interval_count: 1},
             ~D[2018-01-31]
           ) == ~D[2018-02-28]
  end

  @tag :sub
  test "That we can create a subscription" do
    assert {:ok, _s1} = Subscription.new(Plan.new!(Money.new(:USD, 200), :month, 3), ~D[2018-01-01])
  end

  @tag :change
  test "We can change plan in a subscription" do
    p1 = Plan.new!(Money.new(:USD, 200), :month, 3)
    p2 = Plan.new!(Money.new(:USD, 200), :day, 90)
    today = ~D[2018-01-15]

    s1 = Subscription.new!(p1, ~D[2018-01-01])
    c1 = Subscription.change_plan!(s1, p2, today: today)

    assert c1.plans ==
             [
               {%Money.Subscription.Change{
                  carry_forward: Money.zero(:USD),
                  credit_amount: Money.zero(:USD),
                  credit_amount_applied: Money.zero(:USD),
                  credit_days_applied: 0,
                  credit_period_ends: nil,
                  first_billing_amount: Money.new(:USD, 200),
                  first_interval_starts: ~D[2018-04-01],
                  next_interval_starts: ~D[2018-06-30]
                },
                %Money.Subscription.Plan{
                  interval: :day,
                  interval_count: 90,
                  price: Money.new(:USD, 200)
                }},
               {%Money.Subscription.Change{
                  carry_forward: Money.zero(:USD),
                  credit_amount: Money.zero(:USD),
                  credit_amount_applied: Money.zero(:USD),
                  credit_days_applied: 0,
                  credit_period_ends: nil,
                  first_billing_amount: Money.new(:USD, 200),
                  first_interval_starts: ~D[2018-01-01],
                  next_interval_starts: ~D[2018-04-01]
                },
                %Money.Subscription.Plan{
                  interval: :month,
                  interval_count: 3,
                  price: Money.new(:USD, 200)
                }}
             ]

    # Confirm we can't add a second pending plan
    change_2 = Subscription.change_plan(c1, p1, today: today)

    assert {:error,
            {Subscription.PlanPending, "Can't change plan when a new plan is already pending"}} ==
             change_2
  end

  test "We can detect a pending plan" do
    p1 = Plan.new!(Money.new(:USD, 200), :month, 3)
    p2 = Plan.new!(Money.new(:USD, 200), :day, 90)

    s1 = Subscription.new!(p1, ~D[2018-01-01])
    c1 = Subscription.change_plan!(s1, p2)

    assert Subscription.plan_pending?(c1) == true
  end

  test "we can get current and latest plan" do
    p1 = Plan.new!(Money.new(:USD, 200), :month, 3)
    p2 = Plan.new!(Money.new(:USD, 200), :day, 90)

    s1 = Subscription.new!(p1, ~D[2018-01-01])
    c1 = Subscription.change_plan!(s1, p2)

    {_changes, current} = Subscription.current_plan(c1)
    assert current == p1

    {_changes, latest} = Subscription.latest_plan(c1)
    assert latest == p2
  end

  test "current interval start date when the plan's starts earlier than today" do
    today = ~D[2018-01-10]
    start_date = ~D[2017-01-01]
    plan = Plan.new!(Money.new(:USD, 100), :month, 1)

    assert Subscription.current_interval_start_date(
             {%Change{first_interval_starts: start_date}, plan},
             today: today
           ) == ~D[2018-01-01]
  end

  test "current interval start date when today is within the plan's first interval" do
    today = ~D[2018-01-10]
    start_date = ~D[2018-01-01]
    plan = Plan.new!(Money.new(:USD, 100), :month, 1)

    assert Subscription.current_interval_start_date(
             {%Change{first_interval_starts: start_date}, plan},
             today: today
           ) == ~D[2018-01-01]
  end

  test "current interval start date when today is earlier than the plan's start date" do
    today = ~D[2018-01-10]
    start_date = ~D[2019-01-01]
    plan = Plan.new!(Money.new(:USD, 100), :month, 1)

    assert Subscription.current_interval_start_date(
             {%Change{first_interval_starts: start_date}, plan},
             today: today
           ) ==
             {:error,
              {Subscription.NoCurrentPlan, "The plan is not current for #{inspect(start_date)}"}}
  end

  describe "pending plan management" do
    test "cancel_pending_plan/2 removes a pending plan" do
      p1 = Plan.new!(Money.new(:USD, 100), :month, 1)
      p2 = Plan.new!(Money.new(:USD, 200), :month, 1)

      subscription = Subscription.new!(p1, ~D[2026-01-01])
      changed = Subscription.change_plan!(subscription, p2, today: ~D[2026-01-15])

      assert Subscription.plan_pending?(changed, today: ~D[2026-01-15])

      cancelled = Subscription.cancel_pending_plan(changed, today: ~D[2026-01-15])
      assert length(cancelled.plans) == 1
      refute Subscription.plan_pending?(cancelled, today: ~D[2026-01-15])
    end

    test "cancel_pending_plan/2 is a no-op when no plan is pending" do
      p1 = Plan.new!(Money.new(:USD, 100), :month, 1)
      subscription = Subscription.new!(p1, ~D[2026-01-01])

      assert Subscription.cancel_pending_plan(subscription, today: ~D[2026-01-15]) ==
               subscription
    end

    test "change_plan!/3 raises when a plan is already pending" do
      p1 = Plan.new!(Money.new(:USD, 100), :month, 1)
      p2 = Plan.new!(Money.new(:USD, 200), :month, 1)
      p3 = Plan.new!(Money.new(:USD, 300), :month, 1)

      subscription =
        Subscription.new!(p1, ~D[2026-01-01])
        |> Subscription.change_plan!(p2, today: ~D[2026-01-15])

      assert_raise Money.Subscription.PlanPending, fn ->
        Subscription.change_plan!(subscription, p3, today: ~D[2026-01-15])
      end
    end
  end

  describe "current_plan_start_date/1" do
    test "returns nil when the subscription has no plans" do
      assert Subscription.current_plan_start_date(%{plans: []}) == nil
    end
  end

  describe "change_plan effective option variants" do
    test "effective: :immediately prorates from today" do
      p1 = %{interval: :day, interval_count: 30, price: Money.new(:USD, 100)}
      p2 = %{interval: :day, interval_count: 30, price: Money.new(:USD, 200)}

      {:ok, immediate} =
        Subscription.change_plan(
          p1,
          p2,
          current_interval_started: ~D[2026-01-01],
          effective: :immediately,
          today: ~D[2026-01-16]
        )

      {:ok, dated} =
        Subscription.change_plan(
          p1,
          p2,
          current_interval_started: ~D[2026-01-01],
          effective: ~D[2026-01-16],
          today: ~D[2026-01-16]
        )

      assert immediate == dated
    end

    test "a missing required option returns an error, and raises in change_plan!/3" do
      p1 = %{interval: :day, interval_count: 30, price: Money.new(:USD, 100)}
      p2 = %{interval: :day, interval_count: 30, price: Money.new(:USD, 200)}

      assert Subscription.change_plan(p1, p2, effective: ~D[2026-01-16]) ==
               {:error,
                {ArgumentError, "change_plan requires the option :current_interval_started"}}

      assert_raise ArgumentError, ~r/change_plan requires the option/, fn ->
        Subscription.change_plan!(p1, p2, effective: ~D[2026-01-16])
      end
    end
  end

  describe "change_plan/3 credit" do
    test "is rounded once from its exact value" do
      assert %Change{} =
               change =
               change(plan("35", :day, 30), plan("70", :day, 30), ~D[2026-01-01], ~D[2026-01-28])

      assert change.credit_amount == Money.new(:USD, "3.50")
      assert change.first_billing_amount == Money.new(:USD, "66.50")
    end

    test "is measured over the days of the interval that was paid for" do
      # 15 January to 15 February has 31 days; a month from 31 January has 28.
      change = change(plan("31"), plan("62"), ~D[2026-01-15], ~D[2026-01-31])

      assert change.credit_amount == Money.new(:USD, "15.00")
      assert change.first_billing_amount == Money.new(:USD, "47.00")
    end

    test "is one day's price less for each day used, for every month of the year" do
      for month <- 1..12, day <- [1, 15, 28, 29, 30, 31], day <= days_in_month(month) do
        started = Date.new!(2026, month, day)
        days = Subscription.plan_days(plan("1"), started)
        current = plan(Integer.to_string(days))

        for used <- 0..(days - 1) do
          change = change(current, plan("1000"), started, Date.add(started, used))
          assert Money.equal?(change.credit_amount, Money.new(:USD, days - used))
        end
      end
    end

    test "does not follow the caller's Decimal context" do
      expected = change(plan("35"), plan("70"), ~D[2026-01-01], ~D[2026-01-20])

      Decimal.Context.with(%Decimal.Context{precision: 2}, fn ->
        assert change(plan("35"), plan("70"), ~D[2026-01-01], ~D[2026-01-20]) == expected
      end)
    end

    test "is rounded with the :round option" do
      for {mode, credit} <- [up: "5.17", down: "5.16", half_even: "5.16", ceiling: "5.17"] do
        # 10 * 16 / 31 is 5.1612…
        change =
          change(plan("10"), plan("20"), ~D[2026-01-01], ~D[2026-01-16], round: mode)

        assert change.credit_amount == Money.new(:USD, credit)
      end
    end

    @tag :digital_token
    test "is a quotient of 34 digits in a digital token" do
      token = "X9J9K872S"
      current = Plan.new!(Money.new(token, "10"), :day, 30)
      new = Plan.new!(Money.new(token, "20"), :day, 30)

      change = change(current, new, ~D[2026-01-01], ~D[2026-01-30])

      assert change.credit_amount ==
               Money.new(token, "0.3333333333333333333333333333333333")
    end
  end

  describe "change_plan/3 credit days" do
    test "are the days remaining for a plan of the same price and length" do
      current = plan("35", :day, 30)

      for used <- 0..29, mode <- [:up, :down, :half_even] do
        effective = Date.add(~D[2026-01-01], used)

        change =
          change(current, current, ~D[2026-01-01], effective, prorate: :period, round: mode)

        assert change.credit_days_applied == 30 - used
        assert change.credit_period_ends == ~D[2026-01-30]
        assert change.next_interval_starts == ~D[2026-03-02]
      end
    end

    test "cannot be applied to a free plan" do
      assert {:error, {Subscription.PlanError, message}} =
               Subscription.change_plan(plan("35"), plan("0"),
                 current_interval_started: ~D[2026-01-01],
                 effective: ~D[2026-01-28],
                 prorate: :period
               )

      assert message =~ "price of zero"
    end

    test "are none, with no period to end, when there is nothing to apply" do
      for current <- ["0", "0.01"] do
        change =
          change(plan(current), plan("1000"), ~D[2026-01-01], ~D[2026-01-15],
            prorate: :period,
            round: :down
          )

        assert change.credit_days_applied == 0
        assert change.credit_period_ends == nil
        assert change.next_interval_starts == ~D[2026-02-15]
      end
    end
  end

  describe "change_plan/3 errors" do
    test "a plan without days returns an error" do
      empty = %{interval: :day, interval_count: 0, price: Money.new(:USD, 5)}

      for prorate <- [:price, :period] do
        options = [
          current_interval_started: ~D[2026-01-01],
          effective: ~D[2026-01-01],
          prorate: prorate
        ]

        assert {:error, {Subscription.PlanError, _}} =
                 Subscription.change_plan(empty, plan("10"), options)
      end
    end

    test "a price that is not finite and an invalid :round return an error" do
      options = [current_interval_started: ~D[2026-01-01], effective: ~D[2026-01-10]]

      for amount <- ["NaN", "Infinity"], prorate <- [:price, :period] do
        price = %Money{currency: :USD, amount: Decimal.new(amount)}
        broken = %{interval: :month, interval_count: 1, price: price}
        options = [prorate: prorate] ++ options

        assert {:error, {_, _}} = Subscription.change_plan(broken, plan("10"), options)
      end

      assert {:error, {ArgumentError, _}} =
               Subscription.change_plan(plan("1"), plan("2"), [round: :bogus] ++ options)
    end
  end

  describe "the billing day" do
    test "is the start day of the first interval in every later one" do
      for started <- Date.range(~D[2023-12-01], ~D[2024-12-31]),
          {interval, count} <- [month: 1, month: 3, month: 13, year: 1, year: 3] do
        subscription = Subscription.new!(plan("10", interval, count), started)

        for index <- 0..14 do
          starts = nth_interval(started, interval, count * index)
          next_starts = nth_interval(started, interval, count * (index + 1))

          for today <- [starts, Date.add(next_starts, -1)] do
            assert Subscription.current_interval_start_date(subscription, today: today) == starts
          end
        end
      end
    end

    test "is February 29th in leap years for a yearly plan that starts on it" do
      subscription = Subscription.new!(plan("10", :year), ~D[2024-02-29])

      for {today, starts} <- [
            {~D[2025-02-27], ~D[2024-02-29]},
            {~D[2025-02-28], ~D[2025-02-28]},
            {~D[2028-02-28], ~D[2027-02-28]},
            {~D[2028-02-29], ~D[2028-02-29]}
          ] do
        assert Subscription.current_interval_start_date(subscription, today: today) == starts
      end

      assert Subscription.plan_days(plan("10", :year), ~D[2024-02-29]) == 365
      assert Subscription.days_remaining(plan("10", :year), ~D[2024-02-29], ~D[2025-02-27]) == 1
    end

    test "does not move an interval that started on another day" do
      january = [first_interval_started: ~D[2026-01-31]]

      assert Subscription.next_interval_starts(plan("1"), ~D[2026-02-10], january) ==
               ~D[2026-03-10]

      assert Subscription.next_interval_starts(plan("1"), ~D[2026-02-28], january) ==
               ~D[2026-03-31]

      assert Subscription.plan_days(plan("1"), ~D[2026-02-28], january) == 31
      assert Subscription.days_remaining(plan("1"), ~D[2026-02-28], ~D[2026-03-01], january) == 30
    end

    test "is the change date for a plan changed within an interval" do
      for prorate <- [:price, :period], effective <- [~D[2026-02-10], ~D[2026-02-27]] do
        change = change(plan("31"), plan("100"), ~D[2026-01-31], effective, prorate: prorate)
        next_starts = Date.shift(effective, month: 1)

        assert change.next_interval_starts == Date.add(next_starts, change.credit_days_applied)
      end

      # February 28th is within the quarter that started on January 31st.
      change = change(plan("90", :month, 3), plan("100"), ~D[2026-01-31], ~D[2026-02-28])
      assert change.next_interval_starts == ~D[2026-03-28]
    end

    test "is kept by a plan changed on a billing day" do
      subscription = Subscription.new!(plan("10"), ~D[2026-01-31])
      changed = Subscription.change_plan!(subscription, plan("20"), today: ~D[2026-02-05])
      {change, _plan} = Subscription.latest_plan(changed)

      assert change.first_interval_starts == ~D[2026-02-28]
      assert change.next_interval_starts == ~D[2026-03-31]

      assert Subscription.current_interval_start_date(changed, today: ~D[2026-04-01]) ==
               ~D[2026-03-31]

      yearly = Subscription.change_plan!(changed, plan("90", :year), today: ~D[2026-03-05])
      monthly = Subscription.change_plan!(yearly, plan("10"), today: ~D[2026-05-05])
      {change, _plan} = Subscription.latest_plan(monthly)

      assert change.first_interval_starts == ~D[2027-03-31]
      assert change.next_interval_starts == ~D[2027-04-30]
    end

    test "is not carried through a plan of days" do
      changed =
        Subscription.new!(plan("10"), ~D[2026-01-31])
        |> Subscription.change_plan!(plan("10", :day, 61), today: ~D[2026-02-05])
        |> Subscription.change_plan!(plan("10"), today: ~D[2026-03-05])

      {change, _plan} = Subscription.latest_plan(changed)

      assert change.first_interval_starts == ~D[2026-04-30]
      assert change.next_interval_starts == ~D[2026-05-30]
    end

    test "agrees between a change and the intervals of the subscription" do
      for started <- Date.range(~D[2024-01-28], ~D[2024-03-02]),
          current <- [plan("10"), plan("10", :month, 3), plan("10", :year)],
          new <- [plan("20"), plan("20", :month, 2), plan("20", :year), plan("20", :day, 30)],
          days <- [0, 1, 20, 28, 29, 30],
          effective <- [:next_period, Date.add(started, days)],
          prorate <- [:price, :period] do
        today = Date.add(started, days)

        changed =
          Subscription.new!(current, started)
          |> Subscription.change_plan!(new, today: today, effective: effective, prorate: prorate)

        {change, _plan} = Subscription.latest_plan(changed)
        next_starts = change.next_interval_starts
        options = [today: next_starts]

        assert Subscription.current_interval_start_date(changed, options) == next_starts
      end
    end

    test "is read from a change without the history of its subscription" do
      change = %Change{
        first_interval_starts: ~D[2026-02-28],
        next_interval_starts: ~D[2026-03-31]
      }

      options = [today: ~D[2026-06-01]]

      assert Subscription.current_interval_start_date({change, plan("1")}, options) ==
               ~D[2026-05-31]

      change = %Change{first_interval_starts: ~D[2026-02-28]}

      assert Subscription.current_interval_start_date({change, plan("1")}, options) ==
               ~D[2026-05-28]

      options = [first_interval_started: ~D[2026-01-30]] ++ options

      assert Subscription.current_interval_start_date({change, plan("1")}, options) ==
               ~D[2026-05-30]
    end
  end

  # A plan of USD 100 changed on January 15th to one of USD 50 has a credit
  # of 54.84, which funds 34 days: one interval of 65 days to March 21st.
  describe "an interval extended by days of credit" do
    setup do
      subscription =
        Subscription.new!(plan("100"), ~D[2026-01-01])
        |> extend(plan("50"), ~D[2026-01-15])

      {:ok, subscription: subscription}
    end

    test "is one interval, and the later ones start from its end", %{subscription: subscription} do
      for {today, starts} <- [
            {~D[2026-01-14], ~D[2026-01-01]},
            {~D[2026-01-15], ~D[2026-01-15]},
            {~D[2026-02-15], ~D[2026-01-15]},
            {~D[2026-03-20], ~D[2026-01-15]},
            {~D[2026-03-21], ~D[2026-03-21]},
            {~D[2026-04-20], ~D[2026-03-21]},
            {~D[2026-04-21], ~D[2026-04-21]}
          ] do
        assert Subscription.current_interval_start_date(subscription, today: today) == starts
      end

      changeset = Subscription.latest_plan(subscription)

      assert Subscription.current_interval_start_date(changeset, today: ~D[2026-03-20]) ==
               ~D[2026-01-15]

      assert Subscription.current_interval_start_date(changeset, today: ~D[2026-04-22]) ==
               ~D[2026-04-21]
    end

    test "is credited with its price and the credit that extended it", context do
      # 104.84 * days left / 65, rounded up.
      for {today, credit} <- [
            {~D[2026-01-15], "104.84"},
            {~D[2026-02-10], "62.91"},
            {~D[2026-02-20], "46.78"},
            {~D[2026-03-20], "1.62"}
          ],
          prorate <- [:price, :period] do
        changed =
          Subscription.change_plan!(context.subscription, plan("80"),
            today: today,
            effective: today,
            prorate: prorate
          )

        {change, _plan} = Subscription.latest_plan(changed)
        assert change.credit_amount == Money.new(:USD, credit)
      end
    end

    test "is credited as an ordinary interval after it ends", %{subscription: subscription} do
      changed =
        Subscription.change_plan!(subscription, plan("80"),
          today: ~D[2026-03-31],
          effective: ~D[2026-03-31]
        )

      {change, _plan} = Subscription.latest_plan(changed)

      # 50 * 21 / 31, of the interval from March 21st to April 21st.
      assert change.credit_amount == Money.new(:USD, "33.88")
    end

    test "ends before a plan changed at the next period", %{subscription: subscription} do
      changed = Subscription.change_plan!(subscription, plan("80"), today: ~D[2026-02-20])
      {change, _plan} = Subscription.latest_plan(changed)

      assert change.first_interval_starts == ~D[2026-03-21]
      assert change.next_interval_starts == ~D[2026-04-21]
      assert Money.zero?(change.credit_amount)
    end

    test "gives the billing day of the plans after it" do
      # A credit of 58 funds 58 days of a plan of 31 for 31 days, from
      # February 1st to March 31st.
      extended =
        Subscription.new!(plan("58", :day, 28), ~D[2026-01-01])
        |> extend(plan("31"), ~D[2026-01-01])

      {change, _plan} = Subscription.latest_plan(extended)
      assert change.next_interval_starts == ~D[2026-03-31]

      changed = Subscription.change_plan!(extended, plan("8"), today: ~D[2026-02-20])
      {change, _plan} = Subscription.latest_plan(changed)
      assert change.first_interval_starts == ~D[2026-03-31]
      assert change.next_interval_starts == ~D[2026-04-30]

      for subscription <- [extended, changed],
          {today, starts} <- [
            {~D[2026-05-01], ~D[2026-04-30]},
            {~D[2026-06-01], ~D[2026-05-31]},
            {~D[2027-03-01], ~D[2027-02-28]},
            {~D[2027-04-01], ~D[2027-03-31]}
          ] do
        assert Subscription.current_interval_start_date(subscription, today: today) == starts
      end
    end

    test "is not confused with a change prorated by price" do
      # A credit above, equal to and below the price of the new plan.
      for price <- ["20", "100", "300"] do
        changed =
          Subscription.new!(plan("100"), ~D[2026-01-01])
          |> Subscription.change_plan!(plan(price),
            today: ~D[2026-01-01],
            effective: ~D[2026-01-01]
          )
          |> Subscription.change_plan!(plan("80"), today: ~D[2026-01-01], effective: ~D[2026-01-01])

        {change, _plan} = Subscription.latest_plan(changed)
        assert Money.equal?(change.credit_amount, Money.new(:USD, price))
      end
    end

    test "leaves the billing day of its first date to a change on that date" do
      changed =
        Subscription.new!(plan("10"), ~D[2026-01-31])
        |> extend(plan("5"), ~D[2026-02-28])
        |> Subscription.change_plan!(plan("20"),
          today: ~D[2026-02-28],
          effective: ~D[2026-02-28]
        )

      {change, _plan} = Subscription.latest_plan(changed)
      assert change.next_interval_starts == ~D[2026-03-31]
    end

    test "neither loses nor gains value over any number of changes on one day" do
      for price <- ["0.07", "1", "35", "99.99", "1000"], mode <- [:up, :down, :half_even] do
        started = ~D[2026-01-31]
        subscription = Subscription.new!(plan(price), started)

        Enum.reduce(1..6, {subscription, Money.new(:USD, price)}, fn index, {current, value} ->
          new = plan(Integer.to_string(10 * index))

          changed =
            Subscription.change_plan!(current, new,
              today: started,
              effective: started,
              prorate: :period,
              round: mode
            )

          {change, _plan} = Subscription.latest_plan(changed)
          assert Money.equal?(change.credit_amount, value)

          {changed, Money.add!(value, new.price)}
        end)
      end
    end

    test "is credited less each day, and never more than was paid", context do
      total = Money.new(:USD, "104.84")

      credits =
        for used <- 0..64 do
          today = Date.add(~D[2026-01-15], used)

          changed =
            Subscription.change_plan!(context.subscription, plan("80"),
              today: today,
              effective: today
            )

          {change, _plan} = Subscription.latest_plan(changed)
          change.credit_amount
        end

      assert hd(credits) == total
      assert credits == Enum.sort(credits, {:desc, Money})
      assert credits == Enum.uniq(credits)
      assert Money.positive?(List.last(credits))
    end

    test "is read from a change that an application stored" do
      change = %Change{
        first_interval_starts: ~D[2026-01-01],
        next_interval_starts: ~D[2026-03-02],
        credit_days_applied: 29,
        credit_amount: Money.new(:USD, "29")
      }

      subscription = %{plans: [{change, plan("31")}]}
      options = [today: ~D[2026-01-31], effective: ~D[2026-01-31]]

      assert {:ok, %{plans: [{changed, _plan} | _]}} =
               Subscription.change_plan(subscription, plan("80"), options)

      assert changed.credit_amount == Money.new(:USD, "30.00")

      broken = %{plans: [{%{change | credit_amount: nil}, plan("31")}]}
      assert {:error, {_, _}} = Subscription.change_plan(broken, plan("80"), options)
    end
  end

  defp extend(subscription, plan, date) do
    options = [today: date, effective: date, prorate: :period]
    Subscription.change_plan!(subscription, plan, options)
  end

  describe "change_plan/3 with an effective date outside the current interval" do
    test "returns an error for a plan and for a subscription" do
      for {interval, count, started, ends} <- [
            {:day, 1, ~D[2026-01-01], ~D[2026-01-02]},
            {:week, 2, ~D[2026-01-01], ~D[2026-01-15]},
            {:month, 1, ~D[2026-01-31], ~D[2026-02-28]},
            {:year, 1, ~D[2024-02-29], ~D[2025-02-28]}
          ],
          prorate <- [:price, :period],
          outside <-
            [Date.add(started, -400), Date.add(started, -1)] ++
              [Date.add(ends, 1), Date.add(ends, 400)] do
        current = plan("100", interval, count)
        options = [effective: outside, prorate: prorate, today: started]
        subscription = Subscription.new!(current, started)

        assert {:error, {Subscription.DateError, message}} =
                 Subscription.change_plan(subscription, plan("20"), options)

        assert message ==
                 "The effective date #{inspect(outside)} is outside the current interval, " <>
                   "which starts on #{inspect(started)} and is followed by the next on " <>
                   "#{inspect(ends)}."

        assert Subscription.change_plan(
                 current,
                 plan("20"),
                 [current_interval_started: started] ++ options
               ) == {:error, {Subscription.DateError, message}}
      end
    end

    test "accepts the first day of the interval and the day the next one starts" do
      subscription = Subscription.new!(plan("100"), ~D[2026-01-31])

      for prorate <- [:price, :period],
          {date, credit} <- [{~D[2026-01-31], "100"}, {~D[2026-02-28], "0"}] do
        options = [today: ~D[2026-01-31], effective: date, prorate: prorate]
        changed = Subscription.change_plan!(subscription, plan("200"), options)
        {change, _plan} = Subscription.latest_plan(changed)
        assert Money.equal?(change.credit_amount, Money.new(:USD, credit))
      end

      options = [today: ~D[2026-01-31]]
      next_period = Subscription.change_plan!(subscription, plan("200"), options)

      on_that_day =
        Subscription.change_plan!(subscription, plan("200"), [effective: ~D[2026-02-28]] ++ options)

      {expected, _plan} = Subscription.latest_plan(next_period)
      {change, _plan} = Subscription.latest_plan(on_that_day)
      assert change.next_interval_starts == ~D[2026-03-31]
      assert change.next_interval_starts == expected.next_interval_starts
      assert Money.equal?(change.first_billing_amount, expected.first_billing_amount)
    end

    test "uses the whole of an interval extended by days of credit" do
      subscription =
        Subscription.new!(plan("100"), ~D[2026-01-01]) |> extend(plan("50"), ~D[2026-01-15])

      for {date, result} <- [
            {~D[2026-01-14], :error},
            {~D[2026-01-15], :ok},
            {~D[2026-03-20], :ok},
            {~D[2026-03-21], :ok},
            {~D[2026-03-22], :error}
          ] do
        options = [today: ~D[2026-02-20], effective: date]
        assert elem(Subscription.change_plan(subscription, plan("80"), options), 0) == result
      end
    end

    test "returns an error for `:immediately` after the interval a plan is given with" do
      options = [
        current_interval_started: ~D[2026-01-01],
        today: ~D[2026-03-01],
        effective: :immediately
      ]

      assert {:error, {Subscription.DateError, _}} =
               Subscription.change_plan(plan("10"), plan("20"), options)
    end
  end

  describe "new/3 with an invalid argument" do
    test "returns an error for a plan without a usable price" do
      for price <- [
            nil,
            10,
            "10",
            %Money{currency: :USD, amount: nil},
            %Money{currency: :USD, amount: Decimal.new("NaN")},
            %Money{currency: :USD, amount: Decimal.new("Infinity")}
          ] do
        bad = %{price: price, interval: :month, interval_count: 1}
        assert_plan_error(Subscription.new(bad, ~D[2026-01-01]))
        assert_raise Subscription.PlanError, fn -> Subscription.new!(bad, ~D[2026-01-01]) end
      end

      for bad <- [nil, :bogus, %{}, %{interval: :month, interval_count: 1}],
          date <- [~D[2026-01-01], :bogus] do
        assert_plan_error(Subscription.new(bad, date))
      end
    end

    test "accepts a price of zero or less" do
      for price <- ["0", "-5"] do
        assert {:ok, %Subscription{}} = Subscription.new(plan(price), ~D[2026-01-01])
      end
    end

    test "returns an error for an invalid date" do
      for bad <- [
            nil,
            "2026-01-01",
            %{~D[2026-01-01] | month: 13},
            %{~D[2026-01-01] | day: nil},
            %{~D[2026-01-01] | calendar: NoSuchCalendar}
          ] do
        assert {:error, {Subscription.DateError, message}} = Subscription.new(plan("10"), bad)
        assert message == "The effective date #{inspect(bad, structs: false)} is invalid."
        refute message =~ "Inspect.Error"
      end
    end

    test "returns an error for options that are not a keyword list" do
      for options <- [nil, :bogus, %{id: 1}, [1], [{:id, 1} | :improper]] do
        assert {:error, {ArgumentError, "The options must be a keyword list" <> _}} =
                 Subscription.new(plan("10"), ~D[2026-01-01], options)
      end
    end
  end

  describe "change_plan/3 with an invalid argument" do
    setup do
      dated = [
        current_interval_started: ~D[2026-01-01],
        today: ~D[2026-01-10],
        effective: ~D[2026-01-10]
      ]

      {:ok, dated: dated, subscription: Subscription.new!(plan("10"), ~D[2026-01-01])}
    end

    test "returns an error for plans in different currencies", context do
      euros = Plan.new!(Money.new(:EUR, 20), :month)

      for current <- [plan("10"), context.subscription],
          effective <- [:next_period, :immediately, ~D[2026-01-10]] do
        options = Keyword.put(context.dated, :effective, effective)

        assert Subscription.change_plan(current, euros, options) ==
                 {:error,
                  {ArgumentError,
                   "Cannot change between plans with different currencies. " <>
                     "Received :USD and :EUR."}}
      end
    end

    test "returns an error for a plan without a usable price", context do
      prices = [
        nil,
        10,
        "10",
        %Money{currency: :USD, amount: nil},
        %Money{currency: :USD, amount: Decimal.new("NaN")},
        %Money{currency: :USD, amount: Decimal.new("Infinity")}
      ]

      plans = for price <- prices, do: %{price: price, interval: :month, interval_count: 1}

      for bad <- [nil, :bogus, "plan", [], %{}, context.subscription | plans],
          effective <- [:next_period, ~D[2026-01-10]] do
        options = Keyword.put(context.dated, :effective, effective)
        on_bad_plan = %{plans: [{%Change{first_interval_starts: ~D[2026-01-01]}, bad}]}

        assert_plan_error(Subscription.change_plan(plan("10"), bad, options))
        assert_plan_error(Subscription.change_plan(context.subscription, bad, options))
        assert_plan_error(Subscription.change_plan(on_bad_plan, plan("20"), options))
      end

      for bad <- [nil, :bogus, "plan", [], %{} | plans] do
        assert_plan_error(Subscription.change_plan(bad, plan("20"), context.dated))
      end
    end

    test "returns an error for an invalid subscription", context do
      first = %Change{first_interval_starts: ~D[2026-01-01]}

      for plans <- [
            nil,
            [1],
            [nil],
            [{nil, plan("10")}],
            [{%{first_interval_starts: ~D[2026-01-01]}, plan("10")}],
            [{%Change{}, plan("10")}],
            [{%{first | first_interval_starts: "2026-01-01"}, plan("10")}],
            [{%{first | next_interval_starts: :soon}, plan("10")}],
            [{%{first | credit_amount: 10, credit_days_applied: 3}, plan("10")}],
            [{%{first | carry_forward: %Money{currency: :USD, amount: nil}}, plan("10")}],
            [{first, plan("10")}, nil],
            [{first, plan("10")} | :improper]
          ] do
        assert_plan_error(Subscription.change_plan(%{plans: plans}, plan("20"), context.dated))
      end

      assert {:error, {Subscription.NoCurrentPlan, _}} =
               Subscription.change_plan(%{plans: []}, plan("20"), context.dated)
    end

    test "returns an error for an invalid date", context do
      for bad <- [
            :bogus,
            "2026-01-10",
            20_260_110,
            %{year: 2026, month: 1, day: 10},
            %{~D[2026-01-10] | month: 13},
            %{~D[2026-01-10] | day: nil},
            %{~D[2026-01-10] | calendar: NoSuchCalendar}
          ],
          current <- [plan("10"), context.subscription] do
        assert_date_error(current, Keyword.put(context.dated, :effective, bad))

        assert_date_error(
          current,
          Keyword.merge(context.dated, today: bad, effective: :immediately)
        )
      end

      for option <- [:current_interval_started, :first_interval_started] do
        assert_date_error(plan("10"), Keyword.put(context.dated, option, "2026-01-01"))
      end

      assert_date_error(context.subscription, today: nil)
    end

    test "returns an error for an invalid option", context do
      for current <- [plan("10"), context.subscription],
          bad <- [
            [prorate: :bogus],
            [prorate: nil],
            [prorate: "price"],
            [round: :bogus],
            [round: nil],
            [round: :bogus, prorate: :period],
            [effective: nil]
          ] do
        options = Keyword.merge(context.dated, bad)

        assert {:error, {ArgumentError, message}} =
                 Subscription.change_plan(current, plan("20"), options)

        assert is_binary(message)
      end

      for current <- [plan("10"), context.subscription],
          options <- [nil, :bogus, %{}, [1, 2], [{:prorate, :price} | :improper]] do
        assert {:error, {ArgumentError, "The options must be a keyword list" <> _}} =
                 Subscription.change_plan(current, plan("20"), options)
      end
    end

    @tag :digital_token
    test "returns an error for an invalid rounding mode of a digital token", context do
      bitcoin = %{price: Money.new("BTC", 1), interval: :month, interval_count: 1}

      for prorate <- [:price, :period] do
        options = Keyword.merge(context.dated, prorate: prorate, round: :bogus)

        assert Subscription.change_plan(bitcoin, bitcoin, options) ==
                 {:error, {ArgumentError, "Invalid :rounding_mode. Found :bogus"}}
      end
    end

    test "raises the exception in change_plan!/3", context do
      euros = Plan.new!(Money.new(:EUR, 20), :month)

      assert_raise ArgumentError, ~r/different currencies/, fn ->
        Subscription.change_plan!(context.subscription, euros, context.dated)
      end

      assert_raise Subscription.DateError, fn ->
        Subscription.change_plan!(context.subscription, plan("20"), effective: :bogus)
      end
    end

    test "leaves `:prorate` and `:round` unread when nothing is prorated", context do
      options = [prorate: nil, round: nil, today: ~D[2026-01-10]]
      changed = Subscription.change_plan!(context.subscription, plan("20"), options)
      {change, _plan} = Subscription.latest_plan(changed)
      assert change.first_interval_starts == ~D[2026-02-01]
    end
  end

  defp assert_date_error(current, options) do
    assert {:error, {Subscription.DateError, message}} =
             Subscription.change_plan(current, plan("20"), options)

    assert message =~ "is invalid"
    refute message =~ "Inspect.Error"
  end

  # Each of these once looped for ever or raised. A plan may be any map, so
  # it need not have come from `Plan.new/3`.
  describe "a plan whose intervals do not advance" do
    @describetag timeout: 10_000

    setup do
      plans =
        for interval <- [:day, :week, :month, :year, :fortnight, nil],
            count <- [0, -1, 1.5, nil, "1"] do
          %{price: Money.new(:USD, 10), interval: interval, interval_count: count}
        end

      {:ok, plans: [%{price: Money.new(:USD, 10), interval: :month} | plans]}
    end

    test "is refused by Plan.new/3" do
      for interval <- [:day, :week, :month, :year], count <- [0, -1, 1.5, nil] do
        assert {:error, {Money.Invalid, _}} =
                 apply(Plan, :new, [Money.new(:USD, 10), interval, count])
      end
    end

    test "is refused by new/3 and current_interval_start_date/2", %{plans: plans} do
      for plan <- plans do
        changeset = {%Change{first_interval_starts: ~D[2026-01-01]}, plan}
        options = [today: ~D[2026-03-01]]

        assert_plan_error(Subscription.new(plan, ~D[2026-01-01]))
        assert_plan_error(Subscription.current_interval_start_date(changeset, options))

        assert_plan_error(Subscription.current_interval_start_date(%{plans: [changeset]}, options))
      end
    end

    test "is refused by change_plan/3 as either plan", %{plans: plans} do
      for bad <- plans, effective <- [:next_period, :immediately, ~D[2026-01-10]] do
        options = [effective: effective, today: ~D[2026-01-10]]
        dated = [current_interval_started: ~D[2026-01-01]] ++ options
        on_bad_plan = %{plans: [{%Change{first_interval_starts: ~D[2026-01-01]}, bad}]}
        on_good_plan = Subscription.new!(plan("10"), ~D[2026-01-01])

        assert_plan_error(Subscription.change_plan(bad, plan("10"), dated))
        assert_plan_error(Subscription.change_plan(plan("10"), bad, dated))
        assert_plan_error(Subscription.change_plan(on_bad_plan, plan("10"), options))
        assert_plan_error(Subscription.change_plan(on_good_plan, bad, options))
      end
    end

    test "does not stop the plans that follow it", %{plans: plans} do
      for bad <- plans do
        subscription = %{
          plans: [
            {%Change{first_interval_starts: ~D[2026-02-28]}, plan("10")},
            {%Change{first_interval_starts: ~D[2026-01-31]}, bad}
          ]
        }

        assert Subscription.current_interval_start_date(subscription, today: ~D[2026-04-01]) ==
                 ~D[2026-03-28]
      end
    end
  end

  defp assert_plan_error(result) do
    assert {:error, {Subscription.PlanError, message}} = result
    assert message =~ "is invalid"
  end

  # The start of the interval `count` months or years after the first, from
  # the first date alone.
  defp nth_interval(started, interval, count) do
    Date.shift(started, [{interval, count}])
  end

  defp plan(price, interval \\ :month, count \\ 1) do
    Plan.new!(Money.new(:USD, price), interval, count)
  end

  defp change(current, new, started, effective, options \\ []) do
    options = [current_interval_started: started, effective: effective] ++ options
    {:ok, change} = Subscription.change_plan(current, new, options)
    change
  end

  defp days_in_month(month) do
    Date.days_in_month(Date.new!(2026, month, 1))
  end

  describe "next_interval_starts/3 interval variants" do
    test "week intervals advance by seven days per count" do
      assert Subscription.next_interval_starts(
               %{interval: :week, interval_count: 2},
               ~D[2026-01-01]
             ) == ~D[2026-01-15]
    end

    test "year intervals advance the year by the count" do
      assert Subscription.next_interval_starts(
               %{interval: :year, interval_count: 3},
               ~D[2026-01-01]
             ) == ~D[2029-01-01]
    end
  end

  describe "Plan constructor and formatting error paths" do
    # `:fortnight` and the integer price are deliberately invalid. Route the
    # calls through apply/3 so the set-theoretic type checker does not flag
    # the intentionally incompatible arguments.
    test "Plan.new!/3 raises for an invalid plan definition" do
      assert_raise Money.Invalid, fn ->
        apply(Plan, :new!, [Money.new(:USD, 100), :fortnight])
      end
    end

    test "Plan.new/3 returns an error for a non-money price" do
      assert {:error, {Money.Invalid, _}} = apply(Plan, :new, [100, :month])
    end

    test "Plan.to_string!/2 raises when the plan cannot be formatted" do
      plan = Plan.new!(Money.new(:USD, 100), :month)

      assert_raise Localize.InvalidLocaleError, fn ->
        Plan.to_string!(plan, locale: "not a locale!!")
      end
    end
  end

  describe "Plan.to_string/2 format option" do
    setup do
      {:ok, plan: Plan.new!(Money.new(:USD, 10), :year)}
    end

    test ":format selects the unit width", %{plan: plan} do
      assert Plan.to_string(plan, locale: :de, format: :narrow) == {:ok, "10,00 $/J"}
    end

    test ":style is accepted as a deprecated alias for :format", %{plan: plan} do
      assert Plan.to_string(plan, locale: :de, style: :narrow) ==
               Plan.to_string(plan, locale: :de, format: :narrow)
    end

    test ":format takes precedence over the deprecated :style", %{plan: plan} do
      assert Plan.to_string(plan, locale: :de, style: :long, format: :narrow) ==
               Plan.to_string(plan, locale: :de, format: :narrow)
    end
  end
end
