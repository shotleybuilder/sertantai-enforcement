defmodule EhsEnforcementWeb.Plugs.RequireOrigin do
  @moduledoc """
  CSRF protection for cookie sessions, from sertantai-auth's session contract
  (ported from SIF). The `sertantai_token` cookie is SameSite=Strict, but a
  sibling subdomain of sertantai.com is same-site, so an unsafe method (any but
  GET, HEAD, OPTIONS) authenticated by the cookie must also carry an `Origin`
  in `:allowed_origins` (enforcement's own frontend), or it gets a 403. A
  request with an explicit `Authorization` header passes: a browser can't be
  made to send one cross-site. Runs after `LoadFromCookie`, which sets
  `:auth_source`.

  The tenant image has no unsafe route today; this guards any added later.
  """
  import Plug.Conn
  require Logger

  @safe ~w(GET HEAD OPTIONS)

  def init(opts), do: opts

  def call(%Plug.Conn{method: method} = conn, _opts) when method in @safe, do: conn

  def call(conn, _opts) do
    if conn.assigns[:auth_source] == :cookie and not allowed_origin?(conn) do
      Logger.warning("Refused a cookie-authenticated #{conn.method}: origin not allowed")

      conn
      |> put_resp_content_type("application/json")
      |> send_resp(403, Jason.encode!(%{success: false, error: "forbidden"}))
      |> halt()
    else
      conn
    end
  end

  defp allowed_origin?(conn) do
    case get_req_header(conn, "origin") do
      [origin] -> origin in Application.get_env(:ehs_enforcement, :allowed_origins, [])
      _ -> false
    end
  end
end
