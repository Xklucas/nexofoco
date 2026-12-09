import Config

# Nos testes o hash de senha usa 1 rodada em vez de 160 mil: fica inseguro, mas rápido.
config :pbkdf2_elixir, :rounds, 1

# A sala vai para o resumo sem esperar o som do fim da sessão
config :nexofoco, NexoFocoWeb.SalaLive, espera_do_resumo_ms: 0

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :nexofoco, NexoFoco.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "nexofoco_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :nexofoco, NexoFocoWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "0at+N6hcB/S68JKw9pygNJVTHiWM2J8x/hhLZiw+OQYfKX22mnYQ2z73Vce6MAkz",
  server: false

# In test we don't send emails
config :nexofoco, NexoFoco.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
