defmodule EhsEnforcementWeb.RoleRoutes do
  @moduledoc """
  The route split by image role (docs-dev/architecture/admin-production-split.md
  §4.2), shared by the tenant and admin router tests so the two can't drift.
  Each entry is `{method, path, controller, action}`.
  """

  @doc "Routes compiled into both images."
  def shared do
    [
      {"GET", "/health", EhsEnforcementWeb.HealthController, :check},
      {"GET", "/api/public/dashboard/stats", EhsEnforcementWeb.Api.DashboardController, :stats},
      {"GET", "/api/agencies", EhsEnforcementWeb.Api.AgencyController, :index},
      {"GET", "/api/cases/1", EhsEnforcementWeb.Api.CasesController, :show},
      {"GET", "/api/notices/1", EhsEnforcementWeb.Api.NoticesController, :show},
      {"GET", "/api/offenders/1", EhsEnforcementWeb.Api.OffendersController, :show},
      {"GET", "/api/offences", EhsEnforcementWeb.Api.OffencesController, :index},
      {"GET", "/api/offences/1", EhsEnforcementWeb.Api.OffencesController, :show},
      {"GET", "/api/unified-data", EhsEnforcementWeb.UnifiedDataController, :index},
      {"GET", "/api/notices", EhsEnforcementWeb.Api.NoticesController, :index},
      {"GET", "/api/tables/cases", EhsEnforcementWeb.Api.TablesController, :show}
    ]
  end

  @doc "Routes compiled into the tenant image only (step 7)."
  def tenant_only do
    [
      {"GET", "/api/session", EhsEnforcementWeb.Api.SessionController, :show}
    ]
  end

  @doc "API routes compiled into the admin image only."
  def admin_api do
    [
      {"GET", "/api/admin/stats", EhsEnforcementWeb.Api.AdminController, :stats},
      {"POST", "/api/agencies", EhsEnforcementWeb.Api.Admin.AgencyController, :create},
      {"PATCH", "/api/agencies/1", EhsEnforcementWeb.Api.Admin.AgencyController, :update},
      {"DELETE", "/api/agencies/1", EhsEnforcementWeb.Api.Admin.AgencyController, :delete},
      {"GET", "/api/scraping/sessions", EhsEnforcementWeb.Api.ScrapingController, :index},
      {"POST", "/api/scraping/start", EhsEnforcementWeb.Api.ScrapingController, :start_scraping},
      {"DELETE", "/api/scraping/stop/1", EhsEnforcementWeb.Api.ScrapingController,
       :stop_scraping},
      {"PATCH", "/api/scraping/sessions/1/complete", EhsEnforcementWeb.Api.ScrapingController,
       :complete_session},
      {"GET", "/api/scraping/subscribe/1", EhsEnforcementWeb.ScrapingSSEController, :subscribe},
      {"GET", "/api/duplicates", EhsEnforcementWeb.Api.DuplicatesController, :index},
      {"DELETE", "/api/duplicates", EhsEnforcementWeb.Api.DuplicatesController, :delete_selected},
      {"GET", "/api/match-reviews", EhsEnforcementWeb.Api.MatchReviewsController, :index},
      {"GET", "/api/match-reviews/1", EhsEnforcementWeb.Api.MatchReviewsController, :show},
      {"POST", "/api/match-reviews/1/approve", EhsEnforcementWeb.Api.MatchReviewsController,
       :approve},
      {"POST", "/api/match-reviews/1/skip", EhsEnforcementWeb.Api.MatchReviewsController, :skip},
      {"POST", "/api/match-reviews/1/flag", EhsEnforcementWeb.Api.MatchReviewsController, :flag},
      {"PATCH", "/api/cases/1", EhsEnforcementWeb.Api.Admin.CasesController, :update},
      {"PATCH", "/api/notices/1", EhsEnforcementWeb.Api.Admin.NoticesController, :update},
      {"PATCH", "/api/offenders/1", EhsEnforcementWeb.Api.Admin.OffendersController, :update},
      {"POST", "/api/offences", EhsEnforcementWeb.Api.Admin.OffencesController, :create},
      {"PATCH", "/api/offences/1", EhsEnforcementWeb.Api.Admin.OffencesController, :update},
      {"GET", "/api/admin/releases", EhsEnforcementWeb.Api.Admin.ReleasesController, :index},
      {"POST", "/api/admin/releases", EhsEnforcementWeb.Api.Admin.ReleasesController, :create},
      {"GET", "/api/admin/releases/1", EhsEnforcementWeb.Api.Admin.ReleasesController, :show},
      {"POST", "/api/admin/releases/1/checks", EhsEnforcementWeb.Api.Admin.ReleasesController,
       :checks},
      {"POST", "/api/admin/releases/1/approve", EhsEnforcementWeb.Api.Admin.ReleasesController,
       :approve},
      {"POST", "/api/admin/releases/1/reject", EhsEnforcementWeb.Api.Admin.ReleasesController,
       :reject},
      {"POST", "/api/admin/releases/1/rollback", EhsEnforcementWeb.Api.Admin.ReleasesController,
       :rollback},
      {"GET", "/api/admin/release-holds", EhsEnforcementWeb.Api.Admin.ReleasesController, :holds},
      {"POST", "/api/admin/release-holds/1/clear", EhsEnforcementWeb.Api.Admin.ReleasesController,
       :clear_hold}
    ]
  end

  @doc "Browser paths compiled into the admin image only (method, path)."
  def admin_browser do
    for path <- ["/", "/home"], do: {"GET", path}
  end

  @doc """
  The legacy LiveView paths, retired 2026-11-28 (the Svelte frontend serves them).
  Unrouted in both images.
  """
  def retired do
    paths = [
      "/offenders",
      "/offenders/1",
      "/legislation",
      "/legislation/1",
      "/agencies",
      "/reports",
      "/reports/offenders",
      "/about",
      "/docs",
      "/privacy",
      "/terms",
      "/support",
      "/contact"
    ]

    for path <- paths, do: {"GET", path}
  end

  @doc """
  The local GitHub login's paths, retired in split step 4b (admin access is the
  admin gate's from step 8). Unrouted in both images.
  """
  def retired_login do
    [
      {"GET", "/sign-in"},
      {"GET", "/sign-out"},
      {"GET", "/reset"},
      {"GET", "/auth/user/github"},
      {"GET", "/auth/user/github/callback"},
      {"GET", "/api/user"}
    ]
  end

  @doc """
  Retired in split step 7 (#15): NL Query (§4.10) and the shape gatekeeper.
  Unrouted in both images.
  """
  def retired_step7 do
    [
      {"POST", "/api/nl-query"},
      {"POST", "/api/nl-query/test"},
      {"POST", "/api/gatekeeper/authorize_shape"}
    ]
  end

  @doc "The admin-only paths as `{method, path}`, browser and API."
  def admin_paths do
    admin_browser() ++
      Enum.map(admin_api(), fn {method, path, _, _} -> {method, path} end) ++
      [{"POST", "/consent"}]
  end

  @doc "Whether the router has a route for `method` and `path`."
  def routed?(method, path),
    do: Phoenix.Router.route_info(EhsEnforcementWeb.Router, method, path, "localhost") != :error
end
