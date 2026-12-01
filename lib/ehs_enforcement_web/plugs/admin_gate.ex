defmodule EhsEnforcementWeb.Plugs.AdminGate do
  @moduledoc """
  The prod admin gate (admin-production-split.md §4.6, split step 8a): it
  turns the identity that nginx and oauth2-proxy verified into an
  `EhsEnforcement.Admin.Actor`. The admin image's `:api` and `:admin_sse`
  pipelines plug it in prod (`:admin_actor_plug`); dev and test plug
  `AdminStandIn` instead.

  nginx strips any client-supplied `X-Auth-Request-*` and `X-Admin-Proxy-Token`,
  then sets `X-Auth-Request-User` from oauth2-proxy's `auth_request` answer and
  `X-Admin-Proxy-Token` to a secret only nginx and this app hold. The checks:
  - exactly one `x-admin-proxy-token`, equal to `:admin_proxy_token`
    (constant-time); an unset or empty configured token refuses everything;
  - exactly one `x-auth-request-user`, in `:admin_github_logins` (compared
    case-insensitively, as GitHub logins are). This allowlist sits behind
    oauth2-proxy's own.

  On success the actor is `Actor.admin(login)`. On any failure it sets
  nothing and logs the reason only, never a header value; `RequireAdminActor`
  then answers 403. So there is one refusal path.
  """
  @behaviour Plug

  import Plug.Conn
  require Logger

  alias EhsEnforcement.Admin.Actor

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    with :ok <- check_token(conn),
         {:ok, login} <- allowed_login(conn) do
      # Error reports (#25) carry the admin's GitHub login, no other header.
      Sentry.Context.set_user_context(%{id: login})
      Ash.PlugHelpers.set_actor(conn, Actor.admin(login))
    else
      {:error, reason} ->
        Logger.warning("admin gate refused: #{reason} (#{conn.method} #{conn.request_path})")
        conn
    end
  end

  defp check_token(conn) do
    expected = Application.get_env(:ehs_enforcement, :admin_proxy_token)

    case get_req_header(conn, "x-admin-proxy-token") do
      _any when not is_binary(expected) or expected == "" ->
        {:error, :no_token_configured}

      [] ->
        {:error, :no_proxy_token}

      [token] ->
        if Plug.Crypto.secure_compare(token, expected), do: :ok, else: {:error, :bad_proxy_token}

      _many ->
        {:error, :repeated_proxy_token}
    end
  end

  defp allowed_login(conn) do
    allowlist =
      :ehs_enforcement
      |> Application.get_env(:admin_github_logins, [])
      |> Enum.map(&String.downcase/1)

    case get_req_header(conn, "x-auth-request-user") do
      [] ->
        {:error, :no_user}

      [login] when login != "" ->
        if String.downcase(login) in allowlist,
          do: {:ok, login},
          else: {:error, :login_not_allowed}

      [_empty] ->
        {:error, :no_user}

      _many ->
        {:error, :repeated_user}
    end
  end
end
