defmodule EhsEnforcementWeb.Role.TenantRouterTest do
  @moduledoc """
  The tenant image (ENFORCEMENT_ROLE=tenant) compiles in no admin route and starts
  no Oban (docs-dev/architecture/admin-production-split.md §4.1–4.2). Runs only in
  the tenant build; see test/test_helper.exs.
  """
  use EhsEnforcementWeb.ConnCase, async: true

  alias EhsEnforcementWeb.RoleRoutes

  @moduletag :tenant_only

  test "the build is the tenant role" do
    assert Application.fetch_env!(:ehs_enforcement, :role) == :tenant
  end

  test "every admin path is unrouted" do
    routed = Enum.filter(RoleRoutes.admin_paths(), fn {m, p} -> RoleRoutes.routed?(m, p) end)
    assert routed == []
  end

  test "the retired LiveView paths are unrouted" do
    routed = Enum.filter(RoleRoutes.retired(), fn {m, p} -> RoleRoutes.routed?(m, p) end)
    assert routed == []
  end

  test "the retired local login's paths are unrouted (split step 4b)" do
    routed = Enum.filter(RoleRoutes.retired_login(), fn {m, p} -> RoleRoutes.routed?(m, p) end)
    assert routed == []
  end

  test "NL Query and the shape gatekeeper are unrouted (split step 7)" do
    routed = Enum.filter(RoleRoutes.retired_step7(), fn {m, p} -> RoleRoutes.routed?(m, p) end)
    assert routed == []
  end

  test "every shared and tenant-only route is routed to its controller" do
    for {method, path, controller, action} <- RoleRoutes.shared() ++ RoleRoutes.tenant_only() do
      assert %{plug: ^controller, plug_opts: ^action} =
               Phoenix.Router.route_info(EhsEnforcementWeb.Router, method, path, "localhost"),
             "#{method} #{path}"
    end
  end

  test "an admin write returns 404 over HTTP", %{conn: conn} do
    assert patch(conn, "/api/cases/1", %{}).status == 404
    assert post(conn, "/api/scraping/start", %{}).status == 404
  end

  test "Oban is not started" do
    ids =
      for {id, _pid, _type, _mods} <- Supervisor.which_children(EhsEnforcement.Supervisor),
          do: id

    refute Oban in ids
    assert Oban.whereis(Oban) == nil
  end
end
