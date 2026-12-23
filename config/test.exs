import Config

config :accumulator, dashboard_samples: true

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :accumulator, AccumulatorWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "4PNl6FixlYBOiZAYTU10Jm7643oVRuCID7Ot5JWCGJ4XIGbZoYovqeLYvtq4y93c",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

config :swoosh, :api_client, false

config :accumulator, Accumulator.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "accumulator_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

config :accumulator,
  serve_dir: Path.expand("../tmp/test_uploads", __DIR__),
  upload_dir: Path.expand("../tmp/test_uploads", __DIR__)

config :bcrypt_elixir, :log_rounds, 1
