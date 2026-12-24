import Config

# Load environment variables from .env.local in development
if config_env() in [:dev, :test] do
  case File.read(".env.local") do
    {:ok, content} ->
      content
      |> String.split("\n")
      |> Enum.each(fn line ->
        line = String.trim(line)

        if line != "" and not String.starts_with?(line, "#") do
          case String.split(line, "=", parts: 2) do
            [key, value] -> System.put_env(String.trim(key), String.trim(value))
            _ -> :ok
          end
        end
      end)

    {:error, _} ->
      # .env.local file doesn't exist, continue without it
      :ok
  end
end

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# The HSE raw store (tools/hse-pull's folder, mounted read-only into the admin
# container; stack#13). Unset, the :load_hse_raw job skips.
if config_env() != :test do
  config :ehs_enforcement, :hse_raw_store, System.get_env("HSE_RAW_STORE")
end

# Development database configuration from environment variables
if config_env() == :dev do
  if db_username = System.get_env("DB_USERNAME") do
    config :ehs_enforcement, EhsEnforcement.Repo,
      username: db_username,
      password: System.get_env("DB_PASSWORD") || "postgres",
      hostname: System.get_env("DB_HOSTNAME") || "localhost",
      port: String.to_integer(System.get_env("DB_PORT") || "5432"),
      database: System.get_env("DB_NAME") || "sertantai_enforcement_dev"
  end

  # Sertantai Auth service URL (JWKS endpoint for EdDSA JWT verification)
  if auth_url = System.get_env("SERTANTAI_AUTH_URL") do
    config :ehs_enforcement, auth_url: auth_url
  end

  # Companies House API configuration
  config :ehs_enforcement, :companies_house, api_key: System.get_env("COMPANIES_HOUSE_API_KEY")

  # AI Enrichment Service configuration
  # Supports multiple providers: :runpod, :openai, :mock
  config :ehs_enforcement, :ai_enrichment,
    # A string: AI.Client.provider_module/1 maps it (blank or unset is off)
    provider: System.get_env("AI_ENRICHMENT_PROVIDER") || "mock",
    # RunPod configuration (OpenAI-compatible API)
    runpod_api_key: System.get_env("RUNPOD_API_KEY"),
    runpod_endpoint: System.get_env("RUNPOD_ENDPOINT"),
    # OpenAI configuration (alternative provider)
    openai_api_key: System.get_env("OPENAI_API_KEY"),
    openai_model: System.get_env("OPENAI_MODEL") || "gpt-4-turbo",
    # Shared settings
    timeout_ms: String.to_integer(System.get_env("AI_ENRICHMENT_TIMEOUT_MS") || "60000"),
    max_retries: String.to_integer(System.get_env("AI_ENRICHMENT_MAX_RETRIES") || "3")
end

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/ehs_enforcement start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :ehs_enforcement, EhsEnforcementWeb.Endpoint, server: true
end

if config_env() == :prod do
  # Error tracking (GlitchTip). Compose passes SENTRY_DSN=${...:-}, which is ""
  # when no DSN is set, and Sentry rejects "". Sentry also reads SENTRY_DSN
  # itself, so the image's CMD unsets an empty one.
  sentry_dsn =
    case System.get_env("SENTRY_DSN") do
      nil -> nil
      "" -> nil
      dsn -> dsn
    end

  config :sentry,
    dsn: sentry_dsn,
    environment_name: System.get_env("SENTRY_ENVIRONMENT") || "production"

  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :ehs_enforcement, EhsEnforcement.Repo,
    # SSL configuration from DATABASE_URL parameters (e.g., ?ssl=false)
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    socket_options: maybe_ipv6,
    # Connection pool configuration for production
    pool_timeout: 30_000,
    ownership_timeout: 60_000,
    timeout: 60_000

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"
  port = String.to_integer(System.get_env("PORT") || "4002")

  config :ehs_enforcement, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :ehs_enforcement, EhsEnforcementWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port
    ],
    secret_key_base: secret_key_base,
    # Allow WebSocket/LiveView connections only from the host this release serves.
    # PHX_HOST is set by the stack compose (enforcement.sertantai.com today), so the
    # origin can't drift from the served host again.
    check_origin: ["//#{host}"]

  # Sertantai Auth service URL (JWKS endpoint for EdDSA JWT verification)
  config :ehs_enforcement,
         :auth_url,
         System.get_env("SERTANTAI_AUTH_URL") ||
           raise("SERTANTAI_AUTH_URL environment variable is missing")

  # Step 7 (#15): the tenant frontend's origin (RequireOrigin).
  config :ehs_enforcement,
    allowed_origins: [System.get_env("FRONTEND_URL") || "https://enforcement.sertantai.com"]

  # The admin gate (split step 8a, §4.6): the secret nginx sends in
  # X-Admin-Proxy-Token, and the GitHub logins allowed behind oauth2-proxy's
  # own allowlist. Admin image only; the tenant image has no admin routes.
  # The role the image was compiled for (config.exs) must match the one it runs
  # as: a missing or different ENFORCEMENT_ROLE would skip the gate's settings
  # below and refuse every admin request (#46), so refuse to boot instead.
  compiled_role = Application.get_env(:ehs_enforcement, :role)
  runtime_role = System.get_env("ENFORCEMENT_ROLE")

  if compiled_role && runtime_role != Atom.to_string(compiled_role),
    do:
      raise(
        "ENFORCEMENT_ROLE is #{inspect(runtime_role)} but this image was compiled as #{compiled_role}"
      )

  if runtime_role == "admin" do
    admin_proxy_token =
      System.get_env("ADMIN_PROXY_TOKEN") ||
        raise("ADMIN_PROXY_TOKEN environment variable is missing")

    if byte_size(admin_proxy_token) < 32,
      do: raise("ADMIN_PROXY_TOKEN must be at least 32 bytes")

    admin_github_logins =
      (System.get_env("ADMIN_GITHUB_LOGINS") || "")
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    if admin_github_logins == [],
      do: raise("ADMIN_GITHUB_LOGINS environment variable is missing or empty")

    config :ehs_enforcement,
      admin_proxy_token: admin_proxy_token,
      admin_github_logins: admin_github_logins,
      # The admin site's own origin, for RequireOrigin's admin mode
      admin_allowed_origins: [
        "https://#{System.get_env("PHX_HOST") || "admin.enforcement.sertantai.com"}"
      ]
  end

  # Companies House API configuration for production
  config :ehs_enforcement, :companies_house, api_key: System.get_env("COMPANIES_HOUSE_API_KEY")

  # AI Enrichment Service configuration for production.
  # Unset or blank (stack's compose passes it empty) means AI is off:
  # AI.Client.provider_module/1 maps the string; a provider needs its key too.
  config :ehs_enforcement, :ai_enrichment,
    provider: System.get_env("AI_ENRICHMENT_PROVIDER"),
    # RunPod configuration (OpenAI-compatible API)
    runpod_api_key: System.get_env("RUNPOD_API_KEY"),
    runpod_endpoint: System.get_env("RUNPOD_ENDPOINT"),
    # OpenAI configuration (alternative provider)
    openai_api_key: System.get_env("OPENAI_API_KEY"),
    openai_model: System.get_env("OPENAI_MODEL") || "gpt-4-turbo",
    # Shared settings
    timeout_ms: String.to_integer(System.get_env("AI_ENRICHMENT_TIMEOUT_MS") || "60000"),
    max_retries: String.to_integer(System.get_env("AI_ENRICHMENT_MAX_RETRIES") || "3")

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :ehs_enforcement, EhsEnforcementWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :ehs_enforcement, EhsEnforcementWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Also, you may need to configure the Swoosh API client of your choice if you
  # are not using SMTP. Here is an example of the configuration:
  #
  #     config :ehs_enforcement, EhsEnforcement.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # For this example you need include a HTTP client required by Swoosh API client.
  # Swoosh supports Hackney and Finch out of the box:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Hackney
  #
  # See https://hexdocs.pm/swoosh/Swoosh.html#module-installation for details.
end
