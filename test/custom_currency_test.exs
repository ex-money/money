defmodule Money.CustomCurrencyTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Money.Currency.Store

  # Idempotent currency creation for setup blocks. Tests in this
  # module register currencies in the global Store, which persists
  # across tests, so re-running (e.g. with `mix test --stale`) or
  # multiple tests sharing a code would otherwise hit
  # CurrencyAlreadyDefinedError.
  defp ensure_currency(code, options) do
    case Money.Currency.new(code, options) do
      {:ok, currency} -> currency
      {:error, %Money.CurrencyAlreadyDefinedError{}} -> Store.get(code)
    end
  end

  # Restarts the custom currency store via its supervisor, exercising the same
  # init path that runs after a crash. Synchronous: when it returns, the store
  # is running and has re-read the `:custom_currencies` configuration.
  defp restart_store do
    :ok = Supervisor.terminate_child(Money.Supervisor, Store)
    {:ok, _pid} = Supervisor.restart_child(Money.Supervisor, Store)
    :ok
  end

  defp restore_config(app, key, previous) do
    if previous do
      Application.put_env(app, key, previous)
    else
      Application.delete_env(app, key)
    end
  end

  # Polls until the supervisor has restarted the store under a new pid.
  defp wait_for_store_restart(old_pid) do
    Enum.reduce_while(1..200, nil, fn _iteration, _acc ->
      case Process.whereis(Store) do
        pid when is_pid(pid) and pid != old_pid ->
          # A GenServer registers its name *before* `init/1` runs, and it is
          # `init/1` that repopulates `:persistent_term`. Block on a synchronous
          # call so initialisation has completed — and the stale pre-crash
          # persistent term has been overwritten — before we read from the store.
          _ = :sys.get_state(pid)
          {:halt, pid}

        _not_yet ->
          Process.sleep(5)
          {:cont, nil}
      end
    end)
  end

  # ── Currency code normalization ───────────────────────────────

  describe "code form and normalization" do
    test "accepts an atom code" do
      assert {:ok, %Localize.Currency{code: :XAT1}} =
               Money.Currency.new(:XAT1, name: "Atom One")
    end

    test "accepts a binary code" do
      assert {:ok, %Localize.Currency{code: :XBN1}} =
               Money.Currency.new("XBN1", name: "Binary One")
    end

    test "accepts a lowercase atom and normalizes to uppercase" do
      assert {:ok, %Localize.Currency{code: :XAT2}} =
               Money.Currency.new(:xat2, name: "Lower Atom")
    end

    test "accepts a lowercase binary and normalizes to uppercase" do
      assert {:ok, %Localize.Currency{code: :XBN2}} =
               Money.Currency.new("xbn2", name: "Lower Binary")
    end

    test "accepts a mixed-case code and normalizes to uppercase" do
      assert {:ok, %Localize.Currency{code: :XMIX}} =
               Money.Currency.new("XmIx", name: "Mixed")
    end
  end

  # ── Valid code formats ────────────────────────────────────────

  describe "accepted code formats" do
    test "3-char private-use code (X[A-Z]{2})" do
      assert {:ok, %Localize.Currency{code: :XAA}} =
               Money.Currency.new(:XAA, name: "Private AA")
    end

    test "4-char custom code" do
      assert {:ok, %Localize.Currency{code: :QFF1}} =
               Money.Currency.new(:QFF1, name: "Frequent Flyer")
    end

    test "10-char custom code (maximum length)" do
      assert {:ok, %Localize.Currency{code: :LONGESTCOD}} =
               Money.Currency.new(:LONGESTCOD, name: "Longest")
    end

    test "custom code with digits after first letter" do
      assert {:ok, %Localize.Currency{code: :A1B2C3}} =
               Money.Currency.new(:A1B2C3, name: "Alphanumeric")
    end
  end

  # ── Rejected code formats ─────────────────────────────────────

  describe "rejected code formats" do
    test "rejects an ISO 4217 code (atom)" do
      assert {:error, %Money.CurrencyAlreadyDefinedError{currency: :USD}} =
               Money.Currency.new(:USD, name: "Duplicate USD")
    end

    test "rejects an ISO 4217 code (binary)" do
      assert {:error, %Money.CurrencyAlreadyDefinedError{currency: :EUR}} =
               Money.Currency.new("EUR", name: "Duplicate EUR")
    end

    test "rejects an ISO 4217 private-use precious-metal code (XAU)" do
      assert {:error, %Money.CurrencyAlreadyDefinedError{currency: :XAU}} =
               Money.Currency.new(:XAU, name: "Gold Dupe")
    end

    test "rejects a duplicate custom code" do
      ensure_currency(:XDUP, name: "First")

      assert {:error, %Money.CurrencyAlreadyDefinedError{currency: :XDUP}} =
               Money.Currency.new(:XDUP, name: "Second")
    end

    test "rejects a 2-character code (too short)" do
      assert {:error, %Money.UnknownCurrencyError{}} =
               Money.Currency.new(:AB, name: "Too Short")
    end

    test "rejects an 11-character code (too long)" do
      assert {:error, %Money.UnknownCurrencyError{}} =
               Money.Currency.new(:ABCDEFGHIJK, name: "Too Long")
    end

    test "rejects a code starting with a digit" do
      assert {:error, %Money.UnknownCurrencyError{}} =
               Money.Currency.new(:"1ABC", name: "Digit Prefix")
    end

    test "rejects a code containing a hyphen" do
      assert {:error, %Money.UnknownCurrencyError{}} =
               Money.Currency.new(:"X-Y", name: "Hyphen")
    end

    test "rejects a code containing a space" do
      assert {:error, %Money.UnknownCurrencyError{}} =
               Money.Currency.new(:"X Y", name: "Space")
    end
  end

  # ── Option defaults ───────────────────────────────────────────

  describe "option defaults" do
    test "requires a :name option" do
      assert {:error, %Money.InvalidCurrencyError{}} = Money.Currency.new(:XNOM1)
    end

    test "requires a :name option when other options provided" do
      assert {:error, %Money.InvalidCurrencyError{}} =
               Money.Currency.new(:XNOM2, digits: 4)
    end

    test ":digits defaults to 2" do
      {:ok, currency} = Money.Currency.new(:XDIG, name: "Digits Default")
      assert currency.digits == 2
    end

    test ":symbol defaults to the uppercase code as a string" do
      {:ok, currency} = Money.Currency.new(:XSYM, name: "Symbol Default")
      assert currency.symbol == "XSYM"
    end

    test ":narrow_symbol defaults to :symbol when :symbol is given" do
      {:ok, currency} = Money.Currency.new(:XNSY, name: "Narrow", symbol: "N$")
      assert currency.narrow_symbol == "N$"
    end

    test ":narrow_symbol defaults to nil when :symbol is not given" do
      {:ok, currency} = Money.Currency.new(:XNSN, name: "Narrow Nil")
      assert currency.narrow_symbol == nil
    end

    test ":alt_code defaults to code" do
      {:ok, currency} = Money.Currency.new(:XALC, name: "AltCode")
      assert currency.alt_code == :XALC
    end

    test ":cash_digits defaults to :digits" do
      {:ok, currency} = Money.Currency.new(:XCSH, name: "Cash", digits: 4)
      assert currency.cash_digits == 4
    end

    test ":tender defaults to false" do
      {:ok, currency} = Money.Currency.new(:XTND, name: "Tender Default")
      assert currency.tender == false
    end

    test ":count defaults to %{other: name}" do
      {:ok, currency} = Money.Currency.new(:XCNT, name: "Count Default")
      assert currency.count == %{other: "Count Default"}
    end

    test ":iso_digits is set from :digits" do
      {:ok, currency} = Money.Currency.new(:XISO, name: "ISO", digits: 8)
      assert currency.iso_digits == 8
    end
  end

  # ── Full options round-trip ───────────────────────────────────

  describe "full options" do
    test "all options propagate to the struct" do
      {:ok, currency} =
        Money.Currency.new(:XFUL,
          name: "Full Currency",
          digits: 8,
          symbol: "F$",
          narrow_symbol: "F",
          round_nearest: 5,
          alt_code: :XFALT,
          cash_digits: 2,
          cash_round_nearest: 1,
          tender: true,
          count: %{one: "Ful", other: "Fuls"}
        )

      assert %Localize.Currency{
               code: :XFUL,
               alt_code: :XFALT,
               name: "Full Currency",
               symbol: "F$",
               narrow_symbol: "F",
               digits: 8,
               rounding: 5,
               cash_digits: 2,
               cash_rounding: 1,
               iso_digits: 8,
               tender: true,
               count: %{one: "Ful", other: "Fuls"}
             } = currency
    end

    test ":round_nearest populates the :rounding field" do
      {:ok, currency} = Money.Currency.new(:XROU, name: "Round", round_nearest: 25)
      assert currency.rounding == 25
    end

    test ":cash_round_nearest populates the :cash_rounding field" do
      {:ok, currency} =
        Money.Currency.new(:XCRO, name: "CashRound", cash_round_nearest: 10)

      assert currency.cash_rounding == 10
    end

    test ":cash_rounding defaults to the :round_nearest increment, or 0" do
      {:ok, currency} = Money.Currency.new(:XCRN, name: "CashRoundNearest", round_nearest: 25)
      assert currency.cash_rounding == 25

      {:ok, currency} = Money.Currency.new(:XCRZ, name: "CashRoundZero")
      assert currency.cash_rounding == 0
    end
  end

  # ── Digits and increments ─────────────────────────────────────

  describe "digits and increments" do
    test "new/2 refuses an increment that is not a non-negative integer" do
      for option <- [:round_nearest, :cash_round_nearest],
          value <- [0.05, 5.0, "0.05", "5", Decimal.new("0.05"), Decimal.new(5), -5, :five, false] do
        assert {:error, %Money.InvalidCurrencyError{message: message}} =
                 Money.Currency.new(:XBAD, [{:name, "Bad"}, {option, value}])

        assert message ==
                 "Invalid #{inspect(option)} for the currency :XBAD. It must be a " <>
                   "non-negative integer in units of the last digit, such as 5 to round " <>
                   "to 0.05 with 2 digits. Found #{inspect(value)}"

        refute :XBAD in Money.Currency.private_currency_codes()
      end
    end

    test "new/2 refuses digits that are not an integer from 0 to 6143" do
      for option <- [:digits, :cash_digits],
          value <- [-1, 6144, 2.0, "2", Decimal.new(2), :two, false] do
        assert {:error, %Money.InvalidCurrencyError{message: message}} =
                 Money.Currency.new(:XBAD, [{:name, "Bad"}, {option, value}])

        assert message ==
                 "Invalid #{inspect(option)} for the currency :XBAD. It must be an " <>
                   "integer from 0 to 6143. Found #{inspect(value)}"

        refute :XBAD in Money.Currency.private_currency_codes()
      end
    end

    test "every accepted definition can be rounded" do
      for digits <- [nil, 0, 3, 6143], increment <- [nil, 0, 1, 25] do
        assert {:ok, currency} =
                 Money.Currency.build(:XBLD,
                   name: "Build",
                   digits: digits,
                   cash_digits: digits,
                   round_nearest: increment,
                   cash_round_nearest: increment
                 )

        for choice <- [:accounting, :cash, :iso] do
          assert {:ok, {_digits, _increment}} =
                   Localize.Currency.rounding_terms(currency, currency_digits: choice)
        end
      end
    end
  end

  # ── Registry integration ──────────────────────────────────────

  describe "registry integration" do
    setup do
      ensure_currency(:XREG, name: "Registry")
      :ok
    end

    test "appears in Money.known_currencies" do
      assert :XREG in Money.known_currencies()
    end

    test "appears in Money.Currency.private_currencies" do
      assert %Localize.Currency{code: :XREG} = Money.Currency.private_currencies()[:XREG]
    end

    test "appears in Money.Currency.private_currency_codes" do
      assert :XREG in Money.Currency.private_currency_codes()
    end

    test "is returned by Money.Currency.currency_for_code/1" do
      assert {:ok, %Localize.Currency{code: :XREG}} =
               Money.Currency.currency_for_code(:XREG)
    end
  end

  # ── Money API integration ────────────────────────────────────

  describe "Money API integration" do
    setup do
      ensure_currency(:XMON, name: "Money API", digits: 2)
      :ok
    end

    test "Money.new/2 accepts the custom currency" do
      assert Money.new(:XMON, 100) == Money.new(:XMON, "100")
    end

    test "Money.new/2 normalizes lowercase input to the registered uppercase code" do
      money = Money.new(:xmon, 100)
      assert money.currency == :XMON
    end

    test "Money.round/1 respects the custom :digits" do
      ensure_currency(:XRN1, name: "Round1", digits: 3)

      assert Money.round(Money.new(:XRN1, "100.12345")) ==
               Money.new(:XRN1, "100.123")
    end

    test "Money.round/1 applies custom :round_nearest" do
      # :round_nearest is an integer increment at the 10^(-digits) scale
      # (matching the CLDR convention). With digits: 2 and round_nearest: 5,
      # the effective rounding increment is 5 * 0.01 = 0.05.
      ensure_currency(:XRN2, name: "Round2", digits: 2, round_nearest: 5)

      assert Money.round(Money.new(:XRN2, "100.12")) ==
               Money.new(:XRN2, "100.10")
    end

    test "Money.round/1 applies custom :round_nearest with no digits" do
      ensure_currency(:XRN3, name: "Round3", digits: 0, round_nearest: 5)

      assert Money.round(Money.new(:XRN3, "123.73")) == Money.new(:XRN3, "125")
      assert Money.round(Money.new(:XRN3, "122.4")) == Money.new(:XRN3, "120")
    end

    # Increments that are even, odd, one, and do not divide a power of
    # ten, as cash and as `:round_nearest`, at zero to three digits. The
    # ISO digits and an integer `:currency_digits` have no increment. The
    # result is the multiple the mode chooses for the amount itself, with
    # the digits kept.
    test "Money.round/2 rounds once to the nearest multiple of a custom increment" do
      ensure_currency(:XRI1, name: "Inc1", digits: 2, cash_round_nearest: 10)
      ensure_currency(:XRI2, name: "Inc2", digits: 2, cash_round_nearest: 3)
      ensure_currency(:XRI3, name: "Inc3", digits: 0, cash_round_nearest: 25)
      ensure_currency(:XRI4, name: "Inc4", digits: 3, cash_round_nearest: 1)
      ensure_currency(:XRI5, name: "Inc5", digits: 2, round_nearest: 20)

      cases = [
        {:XRI1, :cash, 2, 10},
        {:XRI2, :cash, 2, 3},
        {:XRI3, :cash, 0, 25},
        {:XRI4, :cash, 3, 1},
        {:XRI5, :accounting, 2, 20},
        {:XRI5, :iso, 2, 1},
        {:XRI5, 1, 1, 1}
      ]

      failures =
        for {code, currency_digits, digits, increment} <- cases,
            amount <- Money.RoundingOracle.amounts(digits),
            mode <- Money.RoundingOracle.modes(),
            expected = Money.RoundingOracle.round(amount, digits, increment, mode),
            %Money{amount: rounded} =
              Money.round(%Money{currency: code, amount: amount},
                currency_digits: currency_digits,
                rounding_mode: mode
              ),
            not (Decimal.equal?(rounded, expected) and rounded.exp == -digits) do
          {code, Decimal.to_string(amount), mode, Decimal.to_string(rounded),
           Decimal.to_string(expected)}
        end

      assert Enum.take(failures, 10) == []
    end

    test "Money.round/2 with :cash and no cash increment rounds to the cash digits" do
      ensure_currency(:XRN4, name: "Round4", digits: 2)

      assert Money.round(Money.new(:XRN4, "123.456"), currency_digits: :cash) ==
               Money.new(:XRN4, "123.46")
    end

    test "Money.to_string/2 with :cash formats what Money.round/2 with :cash gives" do
      ensure_currency(:XCF1, name: "CashFormat1", digits: 2)
      ensure_currency(:XCF2, name: "CashFormat2", digits: 0)
      ensure_currency(:XCF3, name: "CashFormat3", digits: 2, round_nearest: 5)
      ensure_currency(:XCF4, name: "CashFormat4", digits: 3, cash_digits: 1)

      for {code, expected} <- [XCF1: "123.46", XCF2: "123", XCF3: "123.45", XCF4: "123.5"] do
        money = Money.new(code, "123.456")
        options = [locale: :en, currency_symbol: :none, currency_digits: :cash]

        assert Money.round(money, currency_digits: :cash) == Money.new(code, expected)
        assert Money.to_string(money, options) == {:ok, expected}
        assert {:ok, _range} = Money.to_range_string(money, Money.new(code, 200), options)
      end
    end

    test "Money.split/2 respects the custom :digits" do
      ensure_currency(:XSPL, name: "Split", digits: 4)

      {whole, remainder} = Money.split(Money.new(:XSPL, "100"), 3)
      assert whole == Money.new(:XSPL, "33.3333")
      assert remainder == Money.new(:XSPL, "0.0001")
    end
  end

  # ── Startup registration ──────────────────────────────────────

  describe "application startup registration" do
    test "currencies from :custom_currencies config are registered" do
      previous = Application.get_env(:ex_money, :custom_currencies)

      Application.put_env(:ex_money, :custom_currencies, [
        {:XST1, [name: "Startup One", digits: 3]},
        {:XST2, [name: "Startup Two", symbol: "S2$"]}
      ])

      try do
        assert :ok = Money.Application.register_custom_currencies()

        assert %Localize.Currency{code: :XST1, digits: 3} =
                 Store.get(:XST1)

        assert %Localize.Currency{code: :XST2, symbol: "S2$"} =
                 Store.get(:XST2)
      after
        if previous do
          Application.put_env(:ex_money, :custom_currencies, previous)
        else
          Application.delete_env(:ex_money, :custom_currencies)
        end
      end
    end

    test "a currency registered from config can be formatted with Money.to_string/2" do
      previous = Application.get_env(:ex_money, :custom_currencies)

      Application.put_env(:ex_money, :custom_currencies, [
        {:XSTF, [name: "Startup Formatted", symbol: "₷", digits: 2]}
      ])

      try do
        assert :ok = Money.Application.register_custom_currencies()
        assert {:ok, formatted} = Money.to_string(Money.new(:XSTF, "5"))
        assert formatted == "₷5.00"
      after
        if previous do
          Application.put_env(:ex_money, :custom_currencies, previous)
        else
          Application.delete_env(:ex_money, :custom_currencies)
        end
      end
    end

    test "errors during startup are logged but do not crash" do
      previous = Application.get_env(:ex_money, :custom_currencies)

      Application.put_env(:ex_money, :custom_currencies, [
        # ISO collision — should log a warning
        {:USD, [name: "Bad Dupe"]},
        # Valid currency — should still register after the bad one
        {:XSTK, [name: "Survives Bad Neighbor"]}
      ])

      try do
        log =
          capture_log(fn ->
            assert :ok = Money.Application.register_custom_currencies()
          end)

        assert log =~ "Failed to register custom currency :USD"

        assert %Localize.Currency{code: :XSTK} = Store.get(:XSTK)
      after
        if previous do
          Application.put_env(:ex_money, :custom_currencies, previous)
        else
          Application.delete_env(:ex_money, :custom_currencies)
        end
      end
    end

    test "missing :custom_currencies config is a no-op" do
      previous = Application.get_env(:ex_money, :custom_currencies)
      Application.delete_env(:ex_money, :custom_currencies)

      try do
        assert :ok = Money.Application.register_custom_currencies()
      after
        if previous do
          Application.put_env(:ex_money, :custom_currencies, previous)
        end
      end
    end

    test "malformed :custom_currencies entries are logged and skipped" do
      previous = Application.get_env(:ex_money, :custom_currencies)

      Application.put_env(:ex_money, :custom_currencies, [
        :not_a_tuple,
        {:XBAD2, [name: "Valid After Bad"]}
      ])

      try do
        log =
          capture_log(fn ->
            assert :ok = Money.Application.register_custom_currencies()
          end)

        assert log =~ "Ignoring invalid :custom_currencies entry :not_a_tuple"
        assert %Localize.Currency{code: :XBAD2} = Store.get(:XBAD2)
      after
        restore_config(:ex_money, :custom_currencies, previous)
      end
    end

    test "an entry with an invalid increment is logged, skipped and not configured" do
      previous = Application.get_env(:ex_money, :custom_currencies)

      Application.put_env(:ex_money, :custom_currencies, [
        {:XBDI, name: "Bad Increment", round_nearest: 0.05},
        {:XGDI, name: "Good Increment", round_nearest: 5}
      ])

      try do
        log =
          capture_log(fn ->
            assert :ok = Money.Application.register_custom_currencies()
          end)

        assert log =~ "Invalid :round_nearest for the currency :XBDI"
        refute Money.Currency.configured?(:XBDI)
        assert is_nil(Store.get(:XBDI))
        assert Money.Currency.configured?(:XGDI)
        assert %Localize.Currency{rounding: 5} = Store.get(:XGDI)
        assert {:error, {Money.UnknownCurrencyError, _}} = Money.new(:XBDI, 1)
      after
        restore_config(:ex_money, :custom_currencies, previous)
      end
    end
  end

  # ── Store lifecycle ───────────────────────────────────────────

  describe "custom currency store lifecycle" do
    test "configured currencies are re-registered when the store restarts" do
      previous = Application.get_env(:ex_money, :custom_currencies)

      Application.put_env(:ex_money, :custom_currencies, [
        {:XRST, [name: "Restart Survivor", digits: 2]}
      ])

      try do
        restart_store()
        assert %Localize.Currency{code: :XRST} = Store.get(:XRST)

        # A runtime-only currency (added with new/2, not declared in config)
        # is intentionally not restored after a restart.
        ensure_currency(:XRUN, name: "Runtime Only")
        assert %Localize.Currency{code: :XRUN} = Store.get(:XRUN)

        restart_store()
        assert %Localize.Currency{code: :XRST} = Store.get(:XRST)
        assert Store.get(:XRUN) == nil
      after
        restore_config(:ex_money, :custom_currencies, previous)
        restart_store()
      end
    end

    test "invalid :custom_currencies entries are logged and skipped on restart" do
      previous = Application.get_env(:ex_money, :custom_currencies)

      Application.put_env(:ex_money, :custom_currencies, [
        {:USD, [name: "ISO Collision"]},
        {:XOKK, [name: "Valid Survivor"]}
      ])

      try do
        log = capture_log(fn -> restart_store() end)

        assert log =~ "Failed to register custom currency :USD"
        assert %Localize.Currency{code: :XOKK} = Store.get(:XOKK)
        assert Store.get(:USD) == nil
      after
        restore_config(:ex_money, :custom_currencies, previous)
        restart_store()
      end
    end

    test "the supervisor restarts the store after a crash and re-registers configuration" do
      original_pid = Process.whereis(Store)
      ref = Process.monitor(original_pid)

      # A runtime-only currency should not survive the crash; a configured one
      # (:XCT from config/test.exs) must be re-registered by the restarted store.
      ensure_currency(:XCRA, name: "Crash Casualty")

      Process.exit(original_pid, :kill)
      assert_receive {:DOWN, ^ref, :process, ^original_pid, :killed}

      new_pid = wait_for_store_restart(original_pid)

      assert is_pid(new_pid) and new_pid != original_pid
      assert %Localize.Currency{code: :XCT} = Store.get(:XCT)
      assert Store.get(:XCRA) == nil
    end

    test "Money.Currency.new/2 returns an error when the store is not running" do
      :ok = Supervisor.terminate_child(Money.Supervisor, Store)

      try do
        assert {:error, %Money.CurrencyNotSavedError{}} =
                 Money.Currency.new(:XDWN, name: "Store Down")
      after
        {:ok, _} = Supervisor.restart_child(Money.Supervisor, Store)
      end
    end
  end

  # ── Formatting ────────────────────────────────────────────────

  describe "Money.to_string/2 with a custom currency" do
    test "formats a custom currency using its registered symbol" do
      ensure_currency(:XFMT, name: "Formatted", symbol: "ş", digits: 2)

      assert {:ok, formatted} = Money.to_string(Money.new(:XFMT, "1234.5"))
      assert formatted == "ş 1,234.50"
    end

    test "to_string!/2 formats a custom currency" do
      ensure_currency(:XFMB, name: "Formatted Bang", symbol: "ß", digits: 2)

      assert Money.to_string!(Money.new(:XFMB, "10")) == "ß 10.00"
    end

    test "honours the registered :digits for a custom currency" do
      ensure_currency(:XFM4, name: "Four Digits", symbol: "Ω", digits: 4)

      assert {:ok, formatted} = Money.to_string(Money.new(:XFM4, "1"))
      assert formatted == "Ω 1.0000"
    end

    test "still formats ISO currencies via locale-aware resolution" do
      assert {:ok, "$1,234.50"} = Money.to_string(Money.new(:USD, "1234.5"))
    end
  end

  # ── Code shape predicate ──────────────────────────────────────

  describe "Money.Currency.private_or_custom_code?/1" do
    test "is true for private-use codes" do
      assert Money.Currency.private_or_custom_code?(:XSC)
      assert Money.Currency.private_or_custom_code?("XSC")
    end

    test "is true for custom codes" do
      assert Money.Currency.private_or_custom_code?(:BTCX)
      assert Money.Currency.private_or_custom_code?("QFF1")
      assert Money.Currency.private_or_custom_code?(:A1B2C3)
    end

    test "is false for ISO 4217 codes" do
      refute Money.Currency.private_or_custom_code?(:USD)
      refute Money.Currency.private_or_custom_code?("EUR")
    end

    test "is false for malformed codes" do
      refute Money.Currency.private_or_custom_code?(:AB)
      refute Money.Currency.private_or_custom_code?("ABCDEFGHIJK")
      refute Money.Currency.private_or_custom_code?(:"1ABC")
      refute Money.Currency.private_or_custom_code?("X-Y")
      refute Money.Currency.private_or_custom_code?("")
      refute Money.Currency.private_or_custom_code?(nil)
    end
  end
end
