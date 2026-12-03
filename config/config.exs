# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

# Image role (docs-dev/architecture/admin-production-split.md §4.1): fixed at
# compile time. :tenant serves read-only data and starts no Oban; :admin is the
# superset. dev and test default to :admin; a prod build must name its role, so a
# missing ENFORCEMENT_ROLE fails the build instead of producing an admin image.
enforcement_role =
  case {System.get_env("ENFORCEMENT_ROLE"), config_env()} do
    {"tenant", _env} ->
      :tenant

    {"admin", _env} ->
      :admin

    {nil, env} when env in [:dev, :test] ->
      :admin

    {nil, env} ->
      raise ~s(ENFORCEMENT_ROLE must be set to "tenant" or "admin" for a #{env} build)

    {other, _env} ->
      raise ~s(ENFORCEMENT_ROLE must be "tenant" or "admin", got: #{inspect(other)})
  end

config :ehs_enforcement, :role, enforcement_role

# The schema AshPostgres names explicitly in the queries it builds itself (the
# lateral-join subqueries of relationship loads and aggregates): the image's own
# schema, matching its DB role's search_path (admin-production-split.md §4.3).
# `mix ash.codegen` pins it back to "public" (mix.exs) so snapshots don't change.
config :ehs_enforcement,
       :repo_default_prefix,
       if(enforcement_role == :admin, do: "workbench", else: "public")

config :ash_oban, pro?: false

# Error tracking: GlitchTip (Sentry-compatible; the hub's devkit/errors, #25). Off
# unless SENTRY_DSN is set (prod, see runtime.exs). Every event is tagged with the
# release version, and its text loses email- and JWT-shaped strings before it
# leaves (the fleet master Sertantai.ErrorTracking). Only the admin image runs Oban.
config :sentry,
  release: Mix.Project.config()[:version],
  before_send: {Sertantai.ErrorTracking, :before_send},
  integrations: if(enforcement_role == :admin, do: [oban: [capture_errors: true]], else: [])

# Ash authorisation (admin-production-split.md §4.6). Both images are strict:
# every call is authorised, so a call without an actor is refused. The tenant
# image's policies let anonymous reads of the published resources pass; the
# admin image's want an Admin.Actor, which every request and entry point
# threads down (step 4c, session 2026-11-29-admin-split-actor-sweep).
config :ehs_enforcement, :ash_authorize, :by_default

# Tenant session tokens (step 7, #15; Plugs.JwtAuth). sertantai-auth's iss is
# "AshAuthentication v<version>": only the prefix is stable. :jwt_audience is
# nil until auth#23 gives services their own audience (aud is a version range
# today); when set, aud must equal it.
config :ehs_enforcement,
  jwt_issuer_prefix: "AshAuthentication",
  jwt_audience: nil

# AshOban jobs carry the admin actor; scheduler jobs (no stored actor) run as
# Admin.Actor.system("oban").
config :ash_oban, :actor_persister, EhsEnforcement.Admin.ActorPersister

config :ehs_enforcement,
  ecto_repos: [EhsEnforcement.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configures the endpoint
config :ehs_enforcement, EhsEnforcementWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: EhsEnforcementWeb.ErrorHTML, json: EhsEnforcementWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: EhsEnforcement.PubSub

# Configures the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :ehs_enforcement, EhsEnforcement.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.17.11",
  ehs_enforcement: [
    args:
      ~w(js/app.js --bundle --target=es2017 --outdir=../priv/static/assets --external:/fonts/* --external:/images/*),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "3.4.3",
  ehs_enforcement: [
    args: ~w(
      --config=tailwind.config.js
      --input=css/app.css
      --output=../priv/static/assets/app.css
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [
    :request_id,
    :agency,
    :session_id,
    :enforcement_type,
    :record_id,
    :start_page,
    :max_pages,
    :database,
    :date_from,
    :date_to,
    :action_types,
    :status,
    :pages_processed,
    :cases_created,
    :operation,
    :attempt,
    :retry_event,
    :correlation_id
  ]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Ash configuration
config :ash, :utc_datetime_type, :datetime
config :ash, :disable_async?, true
# Required since Ash 3.3x. :mixed keeps the pre-upgrade behaviour (graphemes in
# Elixir, the data layer's own count in atomic updates); :codepoints is Ash's
# recommendation, left for a later session (#12, 2026-12-01).
config :ash, default_string_length_count: :mixed

# Configure AshPostgres
config :ehs_enforcement, EhsEnforcement.Repo, extensions: [AshPostgres.Repo]

# Ash domain configuration
config :ehs_enforcement,
  ash_domains: [
    EhsEnforcement.Enforcement,
    EhsEnforcement.Consent,
    EhsEnforcement.Events,
    EhsEnforcement.Configuration,
    EhsEnforcement.Scraping
  ]

# Oban configuration for background job processing. Only the admin image starts
# Oban, and its tables live in workbench: Oban qualifies every table with its
# prefix and ignores search_path (admin-production-split.md §4.3).
config :ehs_enforcement, Oban,
  engine: Oban.Engines.Basic,
  prefix: "workbench",
  queues: [default: 10, scraping: 5, metrics: 2, backfill: 3, releases: 1],
  repo: EhsEnforcement.Repo,
  # Cron runs the scheduled actions (AshOban adds their crontab). The Pruner
  # keeps completed, cancelled and discarded jobs for 7 days (session
  # 2026-11-28-metrics-refresh-trigger, #22).
  plugins: [{Oban.Plugins.Cron, []}, {Oban.Plugins.Pruner, max_age: 604_800}]

# Scheduled actions switched off: their workers are dropped from the crontab
# AshOban builds (EhsEnforcement.Application.oban_config/0). The live HSE
# scrapes can't reach HSE from prod; :load_hse_raw loads the raw store instead
# (session 2026-12-03-hse-raw-load). Empty the list to switch them back on.
config :ehs_enforcement, :schedules_off, [
  EhsEnforcement.Enforcement.Case.AshOban.Worker.ScheduledScrapeHse,
  EhsEnforcement.Enforcement.Case.AshOban.Worker.WeeklyScrapeDeep
]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
