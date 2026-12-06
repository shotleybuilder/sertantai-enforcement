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

  `mode: :admin` (the admin image's `:api` pipeline; 8d Finding 2): the admin
  is signed in by oauth2-proxy's cookie, so any unsafe request whose `Origin`
  is not in `:admin_allowed_origins` gets a 403. A request without an `Origin`
  passes (browsers always send one on a cross-site POST; scripts and tests
  don't). Stack's admin vhost refuses foreign origins too; this is the app's
  own copy of that rule.
  """
  import Plug.Conn
  require Logger

  @safe ~w(GET HEAD OPTIONS)

  def init(opts), do: Keyword.get(opts, :mode, :tenant)

  def call(conn, opts) when is_list(opts), do: call(conn, init(opts))
  def call(%Plug.Conn{method: method} = conn, _mode) when method in @safe, do: conn

  def call(conn, :admin) do
    case get_req_header(conn, "origin") do
      [] ->
        conn

      [origin] ->
        if origin in Application.get_env(:ehs_enforcement, :admin_allowed_origins, []),
          do: conn,
          else: refuse(conn)

      _many ->
        refuse(conn)
    end
  end

  def call(conn, :tenant) do
    if conn.assigns[:auth_source] == :cookie and not allowed_origin?(conn) do
      refuse(conn)
    else
      conn
    end
  end

  defp refuse(conn) do
    Logger.warning("Refused an unsafe #{conn.method}: origin not allowed")

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(403, Jason.encode!(%{success: false, error: "forbidden"}))
    |> halt()
  end

  defp allowed_origin?(conn) do
    case get_req_header(conn, "origin") do
      [origin] -> origin in Application.get_env(:ehs_enforcement, :allowed_origins, [])
      _ -> false
    end
  end
end
