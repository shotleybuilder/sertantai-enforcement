defmodule EhsEnforcement.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    # Crashes (including request errors under Bandit) and Logger.error calls go
    # to GlitchTip (#25). It does nothing when no DSN is configured. An
    # {:error, {:already_exist, _}} on an application restart is harmless.
    _ =
      :logger.add_handler(:sentry_handler, Sentry.LoggerHandler, %{
        config: %{
          metadata: [:request_id],
          capture_log_messages: true,
          level: :error,
          rate_limiting: [max_events: 10, interval: 1_000]
        }
      })

    children = [
      EhsEnforcementWeb.Telemetry,
      EhsEnforcement.Repo,
      {DNSCluster, query: Application.get_env(:ehs_enforcement, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: EhsEnforcement.PubSub},
      # Start the Finch HTTP client for sending emails
      {Finch, name: EhsEnforcement.Finch}
    ]

    # Oban (scraping, metrics, backfill jobs) runs only in the admin image
    # (docs-dev/architecture/admin-production-split.md §4.1).
    oban = if EhsEnforcement.Role.admin?(), do: [oban_child()], else: []

    web = [
      # Fetch and cache EdDSA public key from sertantai-auth JWKS endpoint
      EhsEnforcement.Auth.JwksClient,
      # Start to serve requests, typically the last entry
      EhsEnforcementWeb.Endpoint
    ]

    children = children ++ oban ++ web

    # Initialize caching for performance optimization
    EhsEnforcement.Enforcement.init_cache()

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: EhsEnforcement.Supervisor]
    Supervisor.start_link(children, opts)
  end

  defp oban_child, do: {Oban, oban_config()}

  @doc """
  The Oban config: AshOban's (its crontab added) without the scheduled
  actions switched off in `config :ehs_enforcement, :schedules_off`.
  """
  @spec oban_config() :: keyword()
  def oban_config do
    off = Application.get_env(:ehs_enforcement, :schedules_off, [])

    :ehs_enforcement
    |> Application.fetch_env!(:ash_domains)
    |> AshOban.config(Application.fetch_env!(:ehs_enforcement, Oban))
    |> Keyword.update(:plugins, [], fn plugins -> Enum.map(plugins, &drop_off(&1, off)) end)
  end

  defp drop_off({Oban.Plugins.Cron, opts}, off) do
    crontab = Enum.reject(opts[:crontab] || [], fn entry -> elem(entry, 1) in off end)
    {Oban.Plugins.Cron, Keyword.put(opts, :crontab, crontab)}
  end

  defp drop_off(plugin, _off), do: plugin

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    EhsEnforcementWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
