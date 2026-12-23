defmodule Money.Mixfile do
  use Mix.Project

  @version "6.6.0"
  @source_url "https://github.com/ex-money/money"

  def project do
    [
      app: :ex_money,
      version: @version,
      elixir: "~> 1.17",
      name: "Money",
      source_url: @source_url,
      docs: docs(),
      build_embedded: Mix.env() == :prod,
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: description(),
      package: package(),
      test_coverage: [tool: ExCoveralls],
      aliases: aliases(),
      elixirc_paths: elixirc_paths(Mix.env()),
      test_paths: test_paths(Mix.env()),
      dialyzer: [
        plt_add_apps: ~w(inets mix phoenix_html)a,
        flags: [
          :error_handling,
          :unknown,
          :underspecs,
          :extra_return,
          :missing_return
        ]
      ],
      compilers: Mix.compilers()
    ]
  end

  def cli do
    [
      preferred_envs: [
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.html": :test,
        "coveralls.json": :test
      ]
    ]
  end

  defp description do
    """
    Money functions for operations on and localization of a money data type with support
    for ISO 4217 currencies and ISO 24165 digital tokens (crypto currencies).
    """
  end

  defp package do
    [
      maintainers: ["Kip Cole"],
      licenses: ["Apache-2.0"],
      links: %{
        "GitHub" => @source_url,
        "Readme" => "#{@source_url}/blob/v#{@version}/README.md",
        "Changelog" => "#{@source_url}/blob/v#{@version}/CHANGELOG.md"
      },
      files: [
        "lib",
        "config",
        "mix.exs",
        "README.md",
        "CHANGELOG.md",
        "LICENSE.md"
      ]
    ]
  end

  def application do
    [
      mod: {Money.Application, [strategy: :one_for_one, name: Money.Supervisor]},
      extra_applications: [:inets, :logger, :decimal]
    ]
  end

  def docs do
    [
      source_ref: "v#{@version}",
      extras: [
        "README.md",
        "guides/upgrading.md",
        "guides/parsing.md",
        "CHANGELOG.md",
        "LICENSE.md"
      ],
      groups_for_extras: [Guides: ["guides/upgrading.md", "guides/parsing.md"]],
      main: "readme",
      groups_for_modules: groups_for_modules(),
      logo: "logo.png",
      formatters: ["html", "markdown"],
      skip_undefined_reference_warnings_on: ["changelog", "CHANGELOG.md", "README.md"]
    ]
  end

  defp groups_for_modules do
    [
      Currencies: [Money.Currency, Money.Currency.Store, Money.Sigil],
      Financial: [Money.Financial],
      "Exchange Rates": ~r/^Money.ExchangeRates.?/,
      Subscriptions: ~r/^Money.Subscription.?/,
      Internals: [Money.Arithmetic, Money.Proration, Money.Rounding],
      Exceptions: [
        Money.CurrencyAlreadyDefinedError,
        Money.CurrencyNotSavedError,
        Money.ExchangeRateError,
        Money.FormatError,
        Money.Invalid,
        Money.InvalidAmountError,
        Money.InvalidCurrencyError,
        Money.InvalidDigitsError,
        Money.ParseError,
        Money.UnknownCurrencyError
      ]
    ]
  end

  def aliases do
    []
  end

  defp deps do
    [
      {:localize, path: "../../localize/localize", override: true},
      {:digital_token, "~> 2.0", optional: true},
      {:decimal, "~> 3.1"},
      {:phoenix_html, "~> 2.0 or ~> 3.0 or ~> 4.0", optional: true},
      {:dialyxir, "~> 1.0", only: [:dev, :test], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:excoveralls, "~> 0.18", only: :test},
      {:jason, "~> 1.0", optional: true},
      {:stream_data, "~> 1.0", only: [:dev, :test]},
      {:benchee, "~> 1.0", optional: true, only: :dev},
      {:exprof, "~> 0.2", only: :dev, runtime: false},
      {:ex_doc, "~> 0.31", only: [:dev, :release]}
    ] ++ maybe_json_polyfill() ++ maybe_lynx()
  end

  # Lynx proves the laws in `laws/` with Lean (see
  # plans/formal-verification.md). Declared only in the `:laws`
  # environment, so `mix test` and the Elixir 1.17 rows never fetch it:
  # Lynx needs Elixir 1.18 or later, and Elan with `lake` on the path.
  defp maybe_lynx do
    if Mix.env() == :laws do
      [{:lynx, "~> 0.3", only: :laws}]
    else
      []
    end
  end

  defp maybe_json_polyfill do
    if Code.ensure_loaded?(:json) do
      []
    else
      [{:json_polyfill, "~> 0.2 or ~> 1.0"}]
    end
  end

  defp elixirc_paths(:test), do: ["lib", "test", "test/support"]
  defp elixirc_paths(:dev), do: ["lib", "mix"]
  defp elixirc_paths(_), do: ["lib"]

  # The Lynx laws live in `laws/`, outside `test/`, so `mix test` never
  # loads them. Run them with `MIX_ENV=laws mix test`.
  defp test_paths(:laws), do: ["laws"]
  defp test_paths(_), do: ["test"]
end
