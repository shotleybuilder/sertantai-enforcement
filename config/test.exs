import Config

# The admin gate's test stand-in (EhsEnforcementWeb.Plugs.AdminStandIn), in
# place of the prod AdminGate (split step 8a).
config :ehs_enforcement, :admin_actor_plug, EhsEnforcementWeb.Plugs.AdminStandIn
config :ehs_enforcement, :admin_stand_in_login, "test-admin"

# Manual testing mode starts no queues, cron or pruner; AshOban still builds
# the crontab (the schedule tests read it).
config :ehs_enforcement, Oban, testing: :manual

# Set the environment
config :ehs_enforcement, :environment, :test

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
#
# Pool sizing for test environment:
# - max_cases: 4 (concurrent test files)
# - avg connections per test file: 4-8 (heavy LiveView + DB operations)
# - total needed: 4 * 8 = 32 connections
# - formula: System.schedulers_online() * 4 = 8 cores * 4 = 32
config :ehs_enforcement, EhsEnforcement.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  port: 5434,
  database: "ehs_enforcement_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  # Each image's DB role carries its search_path in dev and prod
  # (admin-production-split.md §4.3); the test DB uses postgres, so set it here.
  parameters: [
    search_path:
      if(System.get_env("ENFORCEMENT_ROLE") == "tenant",
        do: "public, app, extensions",
        else: "workbench, extensions"
      )
  ],
  # Increased from * 2 to * 4 for concurrent test stability
  pool_size: System.schedulers_online() * 4,
  # Connection queue management for better reuse under load
  # Log warning if checkout takes > 5s
  queue_target: 5000,
  # Check queue every 1s
  queue_interval: 1000

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :ehs_enforcement, EhsEnforcementWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "qQwK7Em234fldhImb233J+SsBWx/chBaje2paAYNK5G9RkV111KRX0EBS/b1QUwf",
  server: false

# In test we don't send emails
config :ehs_enforcement, EhsEnforcement.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# JwksClient: skip HTTP fetch in tests, use set_test_key/1 instead
config :ehs_enforcement, test_mode: true

config :ehs_enforcement,
  auth_url: "http://localhost:4000",
  jwks_req_plug: {Req.Test, EhsEnforcement.Auth.JwksClient},
  allowed_origins: ["http://localhost:5174"],
  admin_allowed_origins: ["http://localhost:5179"],
  # The admin run includes the :tenant tests, which need the JWKS client
  start_jwks_client: true,
  # HSE's register APIs: no test calls them live (#23)
  hse_req_plug: {Req.Test, EhsEnforcement.Scraping.Hse.Api}

# Never report errors from tests, even if SENTRY_DSN is set in the shell.
config :sentry, dsn: nil, test_mode: true
