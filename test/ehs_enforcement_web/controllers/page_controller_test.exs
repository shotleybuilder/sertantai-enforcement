defmodule EhsEnforcementWeb.PageControllerTest do
  use EhsEnforcementWeb.ConnCase

  for path <- ["/", "/home"] do
    test "GET #{path} redirects to the admin app (#45)", %{conn: conn} do
      conn = get(conn, unquote(path))
      assert redirected_to(conn) == "/admin/releases"
    end
  end
end
