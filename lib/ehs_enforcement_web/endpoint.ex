defmodule EhsEnforcementWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :ehs_enforcement

  # The session will be stored in the cookie and signed,
  # this means its contents can be read but not tampered with.
  # Set :encryption_salt if you would also like to encrypt it.
  @session_options [
    store: :cookie,
    key: "_ehs_enforcement_key",
    signing_salt: "71P5v+1J",
    same_site: "Lax",
    secure: Application.compile_env(:ehs_enforcement, :force_ssl, false)
  ]

  # Admin image only (split step 8a, §4.7): the admin SPA's build, copied into
  # priv/static/admin by the Dockerfile. Its files (/_app/*, and a robots.txt
  # that disallows everything) come first; AdminSpa answers /admin/* with the
  # SPA's 200.html.
  if Application.compile_env!(:ehs_enforcement, :role) == :admin do
    plug Plug.Static,
      at: "/",
      from: {:ehs_enforcement, "priv/static/admin"},
      gzip: false,
      only: ~w(_app robots.txt)

    plug EhsEnforcementWeb.Plugs.AdminSpa
  end

  # Serve at "/" the static files from "priv/static" directory.
  #
  # You should set gzip to true if you are running phx.digest
  # when deploying your static files in production.
  plug Plug.Static,
    at: "/",
    from: :ehs_enforcement,
    gzip: false,
    only: EhsEnforcementWeb.static_paths()

  # Tidewave MCP for AI assistance during development
  if Code.ensure_loaded?(Tidewave) do
    plug Tidewave
  end

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader

    # Only the admin image migrates. The tenant role can't see workbench's
    # schema_migrations, so the check would log an error on every request.
    if Application.compile_env!(:ehs_enforcement, :role) == :admin do
      plug Phoenix.Ecto.CheckRepoStatus, otp_app: :ehs_enforcement
    end
  end

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  # Error reports (GlitchTip, #25): each request starts with an empty context
  # (Bandit reuses a process across keep-alive requests), then scrubbed request
  # data (the fleet master Sertantai.ErrorTracking: no body secrets, cookies,
  # auth headers or client IP).
  plug :clear_error_context
  plug Sentry.PlugContext, Sertantai.ErrorTracking.plug_context_opts()

  plug Plug.MethodOverride
  plug Plug.Head

  # CORS for the dev frontends: the tenant app (localhost:5174) and the admin
  # app (localhost:5179, admin-production-split.md §4.7). In prod both are
  # same-origin behind nginx.
  # credentials: true is required for session cookies to work cross-origin
  plug CORSPlug,
    origin: ["http://localhost:5174", "http://localhost:5179"],
    credentials: true,
    # The Electric client reads these from shape responses (step 7's proxy);
    # cross-origin, the browser hides them unless they're exposed.
    expose:
      ~w(electric-cursor electric-handle electric-offset electric-schema electric-up-to-date)

  plug Plug.Session, @session_options
  plug EhsEnforcementWeb.Router

  defp clear_error_context(conn, _opts) do
    Sentry.Context.clear_all()
    conn
  end
end
