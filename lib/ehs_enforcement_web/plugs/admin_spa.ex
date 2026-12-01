defmodule EhsEnforcementWeb.Plugs.AdminSpa do
  @moduledoc """
  Serves the admin SPA's fallback page (admin-production-split.md §4.7, split
  step 8a). The admin build (`frontend/build-admin`, adapter-static with
  fallback `200.html`) is copied into the admin image's `priv/static/admin`;
  the endpoint serves its files (`/_app/*`, `robots.txt`) with `Plug.Static`,
  and this plug answers every other `GET` or `HEAD` of `/admin` or `/admin/*`
  with `200.html`, so the client router takes over.

  Compiled only into the admin image's endpoint. The page holds no data: the
  API it calls is behind the admin gate, and nginx and oauth2-proxy gate the
  whole admin hostname. With no `200.html` (dev, where the admin app runs on
  Vite), it passes the request on.
  """
  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  def call(%Plug.Conn{method: method, path_info: ["admin" | _]} = conn, _opts)
      when method in ["GET", "HEAD"] do
    # Plug.Static serves the fixed fallback (never a path from the request);
    # with no build it passes, and the request goes on unchanged.
    static = Plug.Static.init(at: "/", from: spa_dir(), only: ~w(200.html), gzip: false)
    served = Plug.Static.call(%{conn | path_info: ["200.html"]}, static)

    if served.halted, do: served, else: conn
  end

  def call(conn, _opts), do: conn

  @doc "The directory the admin build is served from (`:admin_spa_dir`, for tests)."
  def spa_dir do
    Application.get_env(:ehs_enforcement, :admin_spa_dir) ||
      Application.app_dir(:ehs_enforcement, "priv/static/admin")
  end
end
