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

    # One "[scheduled] job=enforcement.<name> ..." line per cron run, for
    # stack's ops digest (#56; the fleet's Sertantai.ScheduledLog). Attached
    # before Oban starts. The name is the AshOban worker's last segment.
    if EhsEnforcement.Role.admin?(), do: :ok = Sertantai.ScheduledLog.attach("enforcement")

    # The tenant image verifies the hub session's JWTs against auth's JWKS; the
    # admin image never does (oauth2-proxy signs it in) and can't reach auth.
    # The test env starts it in both roles: the admin run includes the :tenant tests.
    jwks =
      if EhsEnforcement.Role.tenant?() or
           Application.get_env(:ehs_enforcement, :start_jwks_client, false),
         do: [EhsEnforcement.Auth.JwksClient],
         else: []

    # Start to serve requests, typically the last entry
    web = jwks ++ [EhsEnforcementWeb.Endpoint]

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
    |> Keyword.update(:cron, [], &drop_off(&1, off))
  end

  # The crontab is under Oban 2.24's top-level `:cron` key (config.exs).
  defp drop_off(opts, off) do
    Keyword.update(opts, :crontab, [], fn crontab ->
      Enum.reject(crontab, fn entry -> elem(entry, 1) in off end)
    end)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    EhsEnforcementWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
