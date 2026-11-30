defmodule EhsEnforcementWeb.LoadFromCookie do
  @moduledoc """
  Reads the hub session cookie (`sertantai_token`) into an
  `authorization: Bearer` header for `Plugs.JwtAuth`, following sertantai-auth's
  session contract (as SIF does):

  - if the request carries **any** `Authorization` header, that header alone
    decides: the cookie is never a fallback, so a junk or `Basic` header with a
    valid cookie is refused. `:auth_source` is `:header`;
  - otherwise the cookie, when present, is copied in, and `:auth_source` is
    `:cookie` (which `Plugs.RequireOrigin` checks on unsafe methods).
  """
  import Plug.Conn

  @cookie_name "sertantai_token"

  def init(opts), do: opts

  def call(conn, _opts) do
    if get_req_header(conn, "authorization") != [] do
      assign(conn, :auth_source, :header)
    else
      conn = fetch_cookies(conn)

      case conn.cookies[@cookie_name] do
        token when is_binary(token) and token != "" ->
          conn
          |> put_req_header("authorization", "Bearer " <> token)
          |> assign(:auth_source, :cookie)

        _ ->
          conn
      end
    end
  end
end
