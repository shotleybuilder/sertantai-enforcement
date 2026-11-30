defmodule EhsEnforcementWeb.Role.AdminRouterTest do
  @moduledoc """
  The admin image (the dev/test default) keeps every route, with the split write
  actions routed to `EhsEnforcementWeb.Api.Admin.*`, and starts Oban
  (docs-dev/architecture/admin-production-split.md §4.1–4.2).
  """
  use EhsEnforcementWeb.ConnCase, async: true

  alias EhsEnforcementWeb.RoleRoutes

  test "the build is the admin role" do
    assert Application.fetch_env!(:ehs_enforcement, :role) == :admin
  end

  test "every shared and admin API route is routed to its controller" do
    for {method, path, controller, action} <- RoleRoutes.shared() ++ RoleRoutes.admin_api() do
      assert %{plug: ^controller, plug_opts: ^action} =
               Phoenix.Router.route_info(EhsEnforcementWeb.Router, method, path, "localhost"),
             "#{method} #{path}"
    end
  end

  test "every admin browser path is routed" do
    unrouted = Enum.reject(RoleRoutes.admin_browser(), fn {m, p} -> RoleRoutes.routed?(m, p) end)
    assert unrouted == []
  end

  test "the retired LiveView paths are unrouted" do
    routed = Enum.filter(RoleRoutes.retired(), fn {m, p} -> RoleRoutes.routed?(m, p) end)
    assert routed == []
  end

  test "the retired local login's paths are unrouted (split step 4b)" do
    routed = Enum.filter(RoleRoutes.retired_login(), fn {m, p} -> RoleRoutes.routed?(m, p) end)
    assert routed == []
  end

  test "the tenant-only routes are unrouted (split step 7)" do
    routed =
      Enum.filter(RoleRoutes.tenant_only(), fn {m, p, _, _} -> RoleRoutes.routed?(m, p) end)

    assert routed == []
  end

  test "NL Query and the shape gatekeeper are unrouted (split step 7)" do
    routed = Enum.filter(RoleRoutes.retired_step7(), fn {m, p} -> RoleRoutes.routed?(m, p) end)
    assert routed == []
  end

  test "Oban is started" do
    assert is_pid(Oban.whereis(Oban))
  end
end
