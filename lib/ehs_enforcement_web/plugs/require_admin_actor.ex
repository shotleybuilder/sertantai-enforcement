defmodule EhsEnforcementWeb.Plugs.RequireAdminActor do
  @moduledoc """
  Refuses an admin-image request that carries no `EhsEnforcement.Admin.Actor`:
  HTTP 403, `{"success": false, "error": "forbidden"}`, logged without any
  header values (admin-production-split.md §4.6: "Any failure is a 403").

  It runs after the actor plug (the dev and test stand-in now, step 8's
  `admin_gate.ex` later), so with the stand-in unset (every prod build until
  step 8) every admin request is refused here. The Ash policies stay the inner
  check (session 2026-11-29-admin-split-policies).
  """
  @behaviour Plug

  import Plug.Conn
  require Logger

  alias EhsEnforcement.Admin.Actor

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case Ash.PlugHelpers.get_actor(conn) do
      %Actor{role: :admin} ->
        conn

      _none ->
        Logger.warning(
          "admin request refused: no admin actor (#{conn.method} #{conn.request_path})"
        )

        conn
        |> put_resp_content_type("application/json")
        |> send_resp(403, Jason.encode!(%{success: false, error: "forbidden"}))
        |> halt()
    end
  end
end
