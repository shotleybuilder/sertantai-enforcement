defmodule EhsEnforcementWeb.Plugs.RequireOriginAdminTest do
  @moduledoc "RequireOrigin's admin mode (8d Finding 2), through the admin API."
  use EhsEnforcementWeb.ConnCase, async: false

  defp post_with(conn, origin) do
    conn
    |> then(&if origin, do: put_req_header(&1, "origin", origin), else: &1)
    |> put_req_header("content-type", "application/json")
    |> post("/api/admin/releases")
  end

  test "an unsafe request from a foreign origin is 403", %{conn: conn} do
    conn = post_with(conn, "https://evil.example")
    assert conn.halted
    assert json_response(conn, 403) == %{"success" => false, "error" => "forbidden"}
  end

  test "the admin's own origin passes", %{conn: conn} do
    refute post_with(conn, "http://localhost:5179").status == 403
  end

  test "a request without an Origin passes", %{conn: conn} do
    refute post_with(conn, nil).status == 403
  end

  test "a safe method is never checked", %{conn: conn} do
    conn = conn |> put_req_header("origin", "https://evil.example") |> get("/api/admin/releases")
    assert conn.status == 200
  end
end
