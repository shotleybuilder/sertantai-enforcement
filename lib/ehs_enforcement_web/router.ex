defmodule EhsEnforcementWeb.Router do
  use EhsEnforcementWeb, :router

  @admin_image? Application.compile_env!(:ehs_enforcement, :role) == :admin

  # The read routes both images serve: the admin actor in the admin image, a
  # signed-in tenant in the tenant image.
  @read_pipeline if @admin_image?, do: :api, else: :tenant_api

  # The plug that sets the admin actor (admin-production-split.md §4.6): the
  # stand-in in dev and test, AdminGate (nginx's verified headers) in prod.
  # Fixed at compile time, so a prod build can't carry the stand-in.
  @admin_actor_plug Application.compile_env(
                      :ehs_enforcement,
                      :admin_actor_plug,
                      EhsEnforcementWeb.Plugs.AdminGate
                    )

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_cookies
    plug :fetch_flash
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

    # Admin image only: the actor for every request (§4.6), from
    # @admin_actor_plug; RequireAdminActor refuses a request without one.
    if @admin_image? do
      plug @admin_actor_plug
      plug EhsEnforcementWeb.Plugs.RequireAdminActor
      # A foreign Origin on an unsafe method is refused (8d Finding 2)
      plug EhsEnforcementWeb.Plugs.RequireOrigin, mode: :admin
    end
  end

  # Server-sent events (admin image only): no accepts, the actor as for :api
  pipeline :admin_sse do
    plug @admin_actor_plug
    plug EhsEnforcementWeb.Plugs.RequireAdminActor
  end

  # Tenant image: every API read needs a verified hub session (step 7, #15).
  # The cookie (or an Authorization header) is checked by JwtAuth, which sets
  # the Tenant.Actor; RequireOrigin guards unsafe methods on the cookie.
  pipeline :tenant_api do
    plug :accepts, ["json"]
    plug EhsEnforcementWeb.LoadFromCookie
    plug EhsEnforcementWeb.Plugs.JwtAuth
    plug EhsEnforcementWeb.Plugs.RequireOrigin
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

  # Read API (tenant reads need a hub session since split step 7 / #15)
  scope "/api", EhsEnforcementWeb.Api do
    pipe_through @read_pipeline

    get "/public/dashboard/stats", DashboardController, :stats

    get "/agencies", AgencyController, :index
    get "/cases/:id", CasesController, :show
    get "/notices", NoticesController, :index
    get "/notices/:id", NoticesController, :show
    get "/tables/:table", TablesController, :show
    get "/offenders/:id", OffendersController, :show
    get "/offences", OffencesController, :index
    get "/offences/:id", OffencesController, :show

    # Cases and notices over GridLite's HTTP protocol (svelte-gridlite-kit#70)
    get "/grid/:grid/:kind", GridController, :show
  end

  scope "/api", EhsEnforcementWeb do
    pipe_through @read_pipeline

    # Unified data endpoint - combines Cases and Notices
    get "/unified-data", UnifiedDataController, :index
  end

  # --- Tenant image only ------------------------------------------------------

  unless @admin_image? do
    # The signed-in user's verified claims, for the UI (auth's session contract)
    scope "/api", EhsEnforcementWeb.Api do
      pipe_through :tenant_api

      get "/session", SessionController, :show
    end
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

    # Swoosh mailbox preview in development
    if Application.compile_env(:ehs_enforcement, :dev_routes) do
      scope "/dev" do
        pipe_through :browser

        forward "/mailbox", Plug.Swoosh.MailboxPreview
      end
    end
  end
end
