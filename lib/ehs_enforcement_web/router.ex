defmodule EhsEnforcementWeb.Router do
  use EhsEnforcementWeb, :router

  @admin_image? Application.compile_env!(:ehs_enforcement, :role) == :admin

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_cookies
    plug :fetch_live_flash
    plug :put_root_layout, html: {EhsEnforcementWeb.Layouts, :root}
    plug :protect_from_forgery

    plug :put_secure_browser_headers, %{
      "content-security-policy" =>
        "default-src 'self'; " <>
          "script-src 'self' 'unsafe-inline' 'unsafe-eval'; " <>
          "style-src 'self' 'unsafe-inline'; " <>
          "img-src 'self' data: https:; " <>
          "font-src 'self' data:; " <>
          "connect-src 'self' ws: wss:; " <>
          "frame-ancestors 'none'"
    }

    # No local login since split step 4b; :consent_user is set by nothing yet
    # (step 7's hub JWT), so consent is cookie-only.
    plug EhsEnforcement.Consent.Plug,
      resource: EhsEnforcement.Consent.ConsentSettings,
      user_id_key: :consent_user,
      skip_session_cache: true
  end

  pipeline :api do
    plug :accepts, ["json"]

    # Admin image only: the actor for every request (§4.6). In dev and test the
    # stand-in builds it; in prod it's unset until step 8's admin_gate.ex.
    if @admin_image? do
      plug EhsEnforcementWeb.Plugs.AdminStandIn
      plug EhsEnforcementWeb.Plugs.RequireAdminActor
    end
  end

  # Server-sent events (admin image only): no accepts, the actor as for :api
  pipeline :admin_sse do
    plug EhsEnforcementWeb.Plugs.AdminStandIn
    plug EhsEnforcementWeb.Plugs.RequireAdminActor
  end

  pipeline :api_jwt_authenticated do
    plug :accepts, ["json"]
    plug EhsEnforcementWeb.LoadFromCookie
    plug EhsEnforcementWeb.Plugs.JwtAuth
  end

  # Health check pipeline - no authentication required
  pipeline :health do
    plug :accepts, ["json"]
  end

  # ===========================================================================
  # Routes by image role (docs-dev/architecture/admin-production-split.md §4.2).
  # `@admin_image?` (set above the pipelines) is fixed at compile time from
  # ENFORCEMENT_ROLE, so a tenant build has no admin route compiled in at all:
  # they 404, not 403.
  # ===========================================================================

  # --- Both images ------------------------------------------------------------

  # Health check endpoint - no authentication required
  scope "/", EhsEnforcementWeb do
    pipe_through :health

    get "/health", HealthController, :check
  end

  # Read API (tenant reads; sign-in is required from split step 7 / #15)
  scope "/api", EhsEnforcementWeb.Api do
    pipe_through :api

    get "/public/dashboard/stats", DashboardController, :stats

    get "/agencies", AgencyController, :index
    get "/cases/:id", CasesController, :show
    get "/notices/:id", NoticesController, :show
    get "/offenders/:id", OffendersController, :show
    get "/offences", OffencesController, :index
    get "/offences/:id", OffencesController, :show
  end

  scope "/api", EhsEnforcementWeb do
    pipe_through :api

    # Unified data endpoint - combines Cases and Notices
    get "/unified-data", UnifiedDataController, :index
  end

  # Electric SQL Gatekeeper - JWT authenticated
  scope "/api/gatekeeper", EhsEnforcementWeb do
    pipe_through :api_jwt_authenticated

    post "/authorize_shape", GatekeeperController, :authorize_shape
  end

  # --- Admin image only -------------------------------------------------------

  if @admin_image? do
    # Phoenix-served browser routes (the public pages are the Svelte frontend's;
    # the legacy LiveViews were retired 2026-11-28)
    scope "/", EhsEnforcementWeb do
      pipe_through :browser

      get "/", PageController, :home
      get "/home", PageController, :home

      # Cookie consent, posted by the root layout's consent modal
      post "/consent", ConsentController, :create
    end

    # Natural Language Query Translation (retired in split step 7)
    scope "/api", EhsEnforcementWeb do
      pipe_through :api

      post "/nl-query", NLQueryController, :translate
      post "/nl-query/test", NLQueryController, :test
    end

    # Admin API endpoints
    scope "/api", EhsEnforcementWeb.Api do
      pipe_through :api

      get "/admin/stats", AdminController, :stats

      # Scraping API endpoints
      get "/scraping/sessions", ScrapingController, :index
      post "/scraping/start", ScrapingController, :start_scraping
      delete "/scraping/stop/:session_id", ScrapingController, :stop_scraping
      patch "/scraping/sessions/:id/complete", ScrapingController, :complete_session

      # Duplicates API endpoints
      get "/duplicates", DuplicatesController, :index
      delete "/duplicates", DuplicatesController, :delete_selected

      # Match Reviews API endpoints
      get "/match-reviews", MatchReviewsController, :index
      get "/match-reviews/:id", MatchReviewsController, :show
      post "/match-reviews/:id/approve", MatchReviewsController, :approve
      post "/match-reviews/:id/skip", MatchReviewsController, :skip
      post "/match-reviews/:id/flag", MatchReviewsController, :flag
    end

    # Admin writes (the read halves stay in the shared controllers above)
    scope "/api", EhsEnforcementWeb.Api.Admin do
      pipe_through :api

      post "/agencies", AgencyController, :create
      patch "/agencies/:id", AgencyController, :update
      delete "/agencies/:id", AgencyController, :delete

      patch "/cases/:id", CasesController, :update
      patch "/notices/:id", NoticesController, :update
      patch "/offenders/:id", OffendersController, :update

      post "/offences", OffencesController, :create
      patch "/offences/:id", OffencesController, :update

      # Releases (admin-production-split.md §4.4, step 6c)
      get "/admin/releases", ReleasesController, :index
      post "/admin/releases", ReleasesController, :create
      get "/admin/releases/:id", ReleasesController, :show
      post "/admin/releases/:id/checks", ReleasesController, :checks
      post "/admin/releases/:id/approve", ReleasesController, :approve
      post "/admin/releases/:id/reject", ReleasesController, :reject
      post "/admin/releases/:id/rollback", ReleasesController, :rollback
      get "/admin/release-holds", ReleasesController, :holds
      post "/admin/release-holds/:id/clear", ReleasesController, :clear_hold
    end

    # Server-Sent Events (SSE) for real-time scraping progress
    scope "/api/scraping", EhsEnforcementWeb do
      # The SSE controller handles its own response headers; the pipeline only
      # sets the admin actor
      pipe_through :admin_sse

      get "/subscribe/:session_id", ScrapingSSEController, :subscribe
    end

    # Enable LiveDashboard and Swoosh mailbox preview in development
    if Application.compile_env(:ehs_enforcement, :dev_routes) do
      # If you want to use the LiveDashboard in production, you should put
      # it behind authentication and allow only admins to access it.
      # If your application does not have an admins-only section yet,
      # you can use Plug.BasicAuth to set up some basic authentication
      # as long as you are also using SSL (which you should anyway).
      import Phoenix.LiveDashboard.Router

      scope "/dev" do
        pipe_through :browser

        live_dashboard "/dashboard", metrics: EhsEnforcementWeb.Telemetry
        forward "/mailbox", Plug.Swoosh.MailboxPreview
      end
    end
  end
end
