defmodule EhsEnforcementWeb.Plugs.AdminGateTest do
  @moduledoc """
  The prod admin gate (split step 8a, admin-production-split.md §4.6): the
  identity nginx and oauth2-proxy verified becomes an `Admin.Actor`, and
  anything else is refused by `RequireAdminActor` with a 403.
  """
  use EhsEnforcementWeb.ConnCase, async: false

  import ExUnit.CaptureLog

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcementWeb.Plugs.{AdminGate, RequireAdminActor}

  @token "a-proxy-token-of-at-least-32-bytes-0123456789"
  @login "Octo-Admin"

  setup do
    saved =
      for key <- [:admin_proxy_token, :admin_github_logins],
          do: {key, Application.get_env(:ehs_enforcement, key)}

    Application.put_env(:ehs_enforcement, :admin_proxy_token, @token)
    Application.put_env(:ehs_enforcement, :admin_github_logins, ["octo-admin", "other"])

    on_exit(fn ->
      for {key, value} <- saved, do: Application.put_env(:ehs_enforcement, key, value)
    end)
  end

  defp gate(conn), do: AdminGate.call(conn, AdminGate.init([]))

  defp gated(conn), do: conn |> gate() |> RequireAdminActor.call(RequireAdminActor.init([]))

  defp with_headers(conn, headers),
    do: Enum.reduce(headers, conn, fn {k, v}, c -> put_req_header(c, k, v) end)

  defp assert_refused(conn) do
    refused = gated(conn)
    assert refused.halted
    assert refused.status == 403
    assert Jason.decode!(refused.resp_body) == %{"success" => false, "error" => "forbidden"}
    assert Ash.PlugHelpers.get_actor(refused) == nil
  end

  test "valid_headers_set_admin_actor", %{conn: conn} do
    conn =
      conn
      |> with_headers([{"x-admin-proxy-token", @token}, {"x-auth-request-user", @login}])
      |> gated()

    refute conn.halted
    assert Ash.PlugHelpers.get_actor(conn) == Actor.admin(@login)
  end

  test "missing_identity_refused", %{conn: conn} do
    assert_refused(conn)
    assert_refused(with_headers(conn, [{"x-auth-request-user", @login}]))
    assert_refused(with_headers(conn, [{"x-admin-proxy-token", @token}]))

    assert_refused(
      with_headers(conn, [{"x-admin-proxy-token", @token}, {"x-auth-request-user", ""}])
    )
  end

  test "forged_token_refused", %{conn: conn} do
    for forged <- ["", "wrong", @token <> "x", String.upcase(@token)] do
      assert_refused(
        with_headers(conn, [{"x-admin-proxy-token", forged}, {"x-auth-request-user", @login}])
      )
    end
  end

  test "login_not_on_allowlist_refused", %{conn: conn} do
    assert_refused(
      with_headers(conn, [{"x-admin-proxy-token", @token}, {"x-auth-request-user", "intruder"}])
    )
  end

  test "empty_config_refuses", %{conn: conn} do
    headers = [{"x-admin-proxy-token", @token}, {"x-auth-request-user", @login}]

    for token <- [nil, ""] do
      Application.put_env(:ehs_enforcement, :admin_proxy_token, token)

      assert_refused(
        with_headers(conn, [{"x-admin-proxy-token", ""}, {"x-auth-request-user", @login}])
      )

      assert_refused(with_headers(conn, headers))
    end

    Application.put_env(:ehs_enforcement, :admin_proxy_token, @token)
    Application.put_env(:ehs_enforcement, :admin_github_logins, [])
    assert_refused(with_headers(conn, headers))
  end

  test "two_user_headers_refused", %{conn: conn} do
    conn = with_headers(conn, [{"x-admin-proxy-token", @token}])

    twice = %{
      conn
      | req_headers:
          conn.req_headers ++ [{"x-auth-request-user", @login}, {"x-auth-request-user", "other"}]
    }

    assert_refused(twice)

    two_tokens = %{
      conn
      | req_headers:
          conn.req_headers ++ [{"x-admin-proxy-token", "wrong"}, {"x-auth-request-user", @login}]
    }

    assert_refused(two_tokens)
  end

  test "a refusal is a 403 whose log carries no header value", %{conn: conn} do
    log =
      capture_log(fn ->
        assert_refused(
          with_headers(conn, [
            {"x-admin-proxy-token", "forged-secret-value"},
            {"x-auth-request-user", "intruder-login"}
          ])
        )

        assert_refused(
          with_headers(conn, [
            {"x-admin-proxy-token", @token},
            {"x-auth-request-user", "intruder-login"}
          ])
        )
      end)

    assert log =~ "admin gate refused: bad_proxy_token"
    assert log =~ "admin gate refused: login_not_allowed"
    refute log =~ "forged-secret-value"
    refute log =~ "intruder-login"
    refute log =~ @token
  end

  test "prod plugs the gate, never the stand-in" do
    prod = Config.Reader.read!("config/prod.exs", env: :prod)
    assert get_in(prod, [:ehs_enforcement, :admin_actor_plug]) == AdminGate
  end
end
