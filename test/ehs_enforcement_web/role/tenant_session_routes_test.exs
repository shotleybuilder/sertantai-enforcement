defmodule EhsEnforcementWeb.Role.TenantSessionRoutesTest do
  @moduledoc """
  Every tenant API route needs a hub session (step 7, #15; pass rule 4):
  without one it's a 401, with one it gets through to its controller. `/health`
  stays open. Runs only in the tenant build.
  """
  use EhsEnforcementWeb.ConnCase, async: false

  @moduletag :tenant_only

  alias EhsEnforcement.TenantSession
  alias EhsEnforcementWeb.RoleRoutes

  setup do
    TenantSession.install!()
    :ok
  end

  defp api_routes do
    for {method, path, _, _} <- RoleRoutes.shared() ++ RoleRoutes.tenant_only(),
        path != "/health",
        do: {method, path}
  end

  test "every API route is 401 without a session", %{conn: conn} do
    for {method, path} <- api_routes() do
      conn = dispatch(conn, @endpoint, method, path, nil)

      assert conn.status == 401, "#{method} #{path} gave #{conn.status}"
      assert Jason.decode!(conn.resp_body) == %{"success" => false, "error" => "unauthorized"}
    end
  end

  test "every API route gets past auth with a session", %{conn: conn} do
    for {method, path} <- api_routes() do
      conn = conn |> TenantSession.with_session() |> dispatch(@endpoint, method, path, nil)

      refute conn.status in [401, 403], "#{method} #{path} gave #{conn.status}"
    end
  end

  test "/health is open", %{conn: conn} do
    assert get(conn, "/health").status == 200
  end

  test "GET /api/session returns the verified claims, never the token", %{conn: conn} do
    body = conn |> TenantSession.with_session() |> get("/api/session") |> json_response(200)

    assert body["success"] == true

    assert body["data"] == %{
             "sub" => TenantSession.user_id(),
             "org_id" => TenantSession.org_id(),
             "role" => "member",
             "name" => "Test User",
             "email" => "test@example.com",
             "org_name" => "Test Org"
           }
  end
end
