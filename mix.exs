defmodule Accumulator.MixProject do
  use Mix.Project

  def project do
    [
      app: :accumulator,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps()
    ]
  end

  # Configuration for the OTP application.
  def application do
    [
      mod: {Accumulator.Application, []},
      extra_applications: [:logger, :runtime_tools, :os_mon]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:bcrypt_elixir, "~> 3.0"},
      {:phoenix, "~> 1.7.25"},
      {:phoenix_html, "~> 4.4"},
      {:phoenix_live_reload, "~> 1.6.0", only: :dev},
      {:phoenix_live_view, "~> 1.0.20"},
      {:heroicons, "~> 0.5"},
      {:floki, ">= 0.36.0", only: :test},
      {:phoenix_live_dashboard, "~> 0.8.3"},
      {:esbuild, "~> 0.5", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.2.2", runtime: Mix.env() == :dev},
      {:telemetry_metrics, "~> 0.6"},
      {:telemetry_poller, "~> 1.0"},
      {:jason, "~> 1.4"},
      {:plug_cowboy, "~> 2.9"},
      {:castore, "~> 1.0"},
      {:req, "~> 0.7"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:ecto_sql, "~> 3.14"},
      {:phoenix_ecto, "~> 4.5.1"},
      {:postgrex, "~> 0.22.3"},
      {:zarex, "~> 1.0"},
      {:swoosh, "~> 1.11"},
      {:finch, "~> 0.16"},
      {:ecto_psql_extras, "~> 0.6"},
      {:libcluster, "~> 3.3"},
      {:mdex, "~> 0.14"},
      # Later parser releases also bring mdex_core, which redefines MDEx 0.14 modules.
      {:mdex_native, "~> 0.3.4"},
      {:leaf, "~> 0.18.3"},
      {:tz, "~> 0.26.5"},
      {:tidewave, "~> 0.4", only: :dev},
      {:live_charts, "~> 0.4.0"},
      {:pub_sub_contract, github: "aayushmau5/PubSubContract"},
      {:eha_pubsub_messages, github: "aayushmau5/eha_pubsub_messages"},
      {:ua_parser, "~> 1.10"},
      {:image, "~> 0.62"}
    ]
  end

  # command: mix setup
  defp aliases do
    [
      setup: ["deps.get", "ecto.setup", "assets.setup", "assets.build"],
      "assets.setup": ["tailwind.install --if-missing", "esbuild.install --if-missing"],
      "assets.build": ["tailwind default", "esbuild default"],
      "assets.deploy": ["tailwind default --minify", "esbuild default --minify", "phx.digest"],
      "ecto.setup": ["ecto.create", "ecto.migrate"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"]
    ]
  end
end
