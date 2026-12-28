import Config

# Enable SSL mode for production (required for secure session cookies)
config :ehs_enforcement, :force_ssl, true

config :ehs_enforcement, EhsEnforcementWeb.Endpoint,
  # Force SSL for secure session cookies (nginx handles SSL termination, but we need this for secure cookies)
  force_ssl: [hsts: true, rewrite_on: [:x_forwarded_host, :x_forwarded_port, :x_forwarded_proto]],
  # Use default Bandit configuration (no custom timeouts)
  http: []

# Configures Swoosh API Client
config :swoosh, api_client: Swoosh.ApiClient.Finch, finch_name: EhsEnforcement.Finch

# Disable Swoosh Local Memory Storage
config :swoosh, local: false

# Production logging configuration - Normal production levels
config :logger, level: :info

# Enable Phoenix logging (normal production level)
config :phoenix, :logger, true
config :phoenix, :plug_init_mode, :runtime

# Ash configuration for production
config :ash, :disable_async?, false

# Production environment marker
config :ehs_enforcement, :environment, :prod

# The admin image's actor comes from nginx's verified headers (split step 8a,
# admin-production-split.md §4.6), never the dev stand-in. The router reads
# this at compile time; ADMIN_PROXY_TOKEN and ADMIN_GITHUB_LOGINS are runtime.
config :ehs_enforcement, :admin_actor_plug, EhsEnforcementWeb.Plugs.AdminGate

# Runtime production configuration, including reading
# of environment variables, is done on config/runtime.exs.
