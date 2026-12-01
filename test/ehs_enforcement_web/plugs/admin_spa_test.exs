defmodule EhsEnforcementWeb.Plugs.AdminSpaTest do
  @moduledoc "The admin image serves the admin SPA's fallback for /admin/* (split step 8a, §4.7)."
  use EhsEnforcementWeb.ConnCase, async: false

  alias EhsEnforcementWeb.Plugs.AdminSpa

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    saved = Application.get_env(:ehs_enforcement, :admin_spa_dir)
    Application.put_env(:ehs_enforcement, :admin_spa_dir, dir)
    on_exit(fn -> Application.put_env(:ehs_enforcement, :admin_spa_dir, saved) end)
  end

  defp spa(conn), do: AdminSpa.call(conn, AdminSpa.init([]))

  test "answers /admin and /admin/* with 200.html", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "200.html"), "<html>admin spa</html>")

    for path <- ["/admin", "/admin/", "/admin/releases", "/admin/cases/123/edit"] do
      conn = spa(build_conn(:get, path))
      assert conn.halted
      assert conn.status == 200
      assert conn.resp_body == "<html>admin spa</html>"
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "text/html"
    end
  end

  test "leaves the API, other paths and other methods alone", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "200.html"), "<html>admin spa</html>")

    for conn <- [
          build_conn(:get, "/api/admin/releases"),
          build_conn(:get, "/"),
          build_conn(:get, "/administrator"),
          build_conn(:post, "/admin/releases")
        ] do
      refute spa(conn).halted
    end
  end

  test "passes on when there is no build (dev)" do
    refute spa(build_conn(:get, "/admin/releases")).halted
  end
end
