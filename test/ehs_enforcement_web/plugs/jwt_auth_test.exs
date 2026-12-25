defmodule EhsEnforcementWeb.Plugs.JwtAuthTest do
  @moduledoc """
  The tenant session token checks (admin-production-split.md step 7, #15;
  session 2026-11-30-admin-split-tenant-auth, pass rules 1 and 2): every
  refusal is a 401 and the request goes no further. The plugs run as the
  `:tenant_api` pipeline does: `LoadFromCookie`, `JwtAuth`, `RequireOrigin`.
  """
  use EhsEnforcementWeb.ConnCase, async: false

  @moduletag :tenant

  alias EhsEnforcement.Tenant.Actor
  alias EhsEnforcement.TenantSession
  alias EhsEnforcementWeb.LoadFromCookie
  alias EhsEnforcementWeb.Plugs.{JwtAuth, RequireOrigin}

  setup do
    TenantSession.install!()
    :ok
  end

  defp run(conn) do
    conn = conn |> LoadFromCookie.call([]) |> JwtAuth.call([])
    if conn.halted, do: conn, else: RequireOrigin.call(conn, [])
  end

  defp cookie(token, method \\ :get) do
    build_conn(method, "/api/test") |> TenantSession.with_session(token) |> run()
  end

  defp header(value, method \\ :get) do
    build_conn(method, "/api/test") |> put_req_header("authorization", value) |> run()
  end

  defp assert_refused(conn) do
    assert conn.halted
    assert conn.status == 401
    assert Jason.decode!(conn.resp_body) == %{"success" => false, "error" => "unauthorized"}
    assert Ash.PlugHelpers.get_actor(conn) == nil
  end

  defp claims(overrides), do: TenantSession.claims(overrides)
  defp now, do: System.system_time(:second)

  describe "a valid session" do
    test "from the cookie sets the tenant actor with a bare UUID sub" do
      conn = cookie(TenantSession.token())

      refute conn.halted

      assert %Actor{sub: sub, org_id: org_id, role: :member} = Ash.PlugHelpers.get_actor(conn)
      assert sub == TenantSession.user_id()
      assert org_id == TenantSession.org_id()
      assert conn.assigns.current_tenant_sub == sub
      assert conn.assigns.auth_source == :cookie
      assert conn.assigns.session_claims["email"] == "test@example.com"
      assert conn.assigns.session_claims["sub"] == sub
    end

    test "from an Authorization header" do
      conn = header("Bearer " <> TenantSession.token())

      refute conn.halted
      assert %Actor{} = Ash.PlugHelpers.get_actor(conn)
      assert conn.assigns.auth_source == :header
    end

    test "with nbf 30 s ahead (inside the 60 s leeway)" do
      refute cookie(TenantSession.token(claims(%{"nbf" => now() + 30}))).halted
    end

    test "with a bare UUID sub" do
      refute cookie(TenantSession.token(claims(%{"sub" => TenantSession.user_id()}))).halted
    end

    test "with no nbf" do
      refute cookie(TenantSession.token(claims(%{drop: ["nbf"]}))).halted
    end

    test "with every tenant role (contract v3: owner, admin, member)" do
      for role <- ~w(owner admin member) do
        conn = cookie(TenantSession.token(claims(%{"role" => role})))
        assert %Actor{role: atom} = Ash.PlugHelpers.get_actor(conn)
        assert Atom.to_string(atom) == role
      end
    end

    test "whatever the org_kind (K46 n.a.: published data is the same for every account)" do
      for kind <- [%{"org_kind" => "personal"}, %{"org_kind" => "company"}, %{drop: ["org_kind"]}] do
        conn = cookie(TenantSession.token(claims(kind)))
        refute conn.halted
        assert %Actor{role: :member} = Ash.PlugHelpers.get_actor(conn)
      end
    end
  end

  describe "refused (401)" do
    test "no token" do
      assert_refused(build_conn(:get, "/api/test") |> run())
    end

    test "expired" do
      assert_refused(cookie(TenantSession.token(claims(%{"exp" => now() - 1}))))
    end

    test "missing exp" do
      assert_refused(cookie(TenantSession.token(claims(%{drop: ["exp"]}))))
    end

    test "non-integer exp" do
      assert_refused(cookie(TenantSession.token(claims(%{"exp" => "#{now() + 900}"}))))
    end

    test "nbf more than 60 s ahead" do
      assert_refused(cookie(TenantSession.token(claims(%{"nbf" => now() + 120}))))
    end

    test "forged: an unknown key under its own unknown kid" do
      assert_refused(cookie(TenantSession.token(claims(%{}), key: TenantSession.other_key())))
    end

    test "a known kid signed by the wrong key" do
      token =
        TenantSession.token(claims(%{}),
          key: TenantSession.other_key(),
          kid: TenantSession.kid()
        )

      assert_refused(cookie(token))
    end

    test "no kid header" do
      assert_refused(cookie(TenantSession.token(claims(%{}), kid: nil)))
    end

    test "alg none" do
      assert_refused(cookie(TenantSession.none_token()))
    end

    test "HS256" do
      assert_refused(cookie(TenantSession.token(claims(%{}), alg: "HS256")))
    end

    test "wrong iss" do
      assert_refused(cookie(TenantSession.token(claims(%{"iss" => "https://evil.example"}))))
    end

    test "missing iss" do
      assert_refused(cookie(TenantSession.token(claims(%{drop: ["iss"]}))))
    end

    test "act: socket (a socket ticket)" do
      ticket = claims(%{"act" => "socket", "purpose" => "socket", "svc" => "enforcement"})
      assert_refused(cookie(TenantSession.token(ticket)))
    end

    test "any act claim" do
      assert_refused(cookie(TenantSession.token(claims(%{"act" => "magic_link"}))))
    end

    test "a purpose claim (auth Q4)" do
      assert_refused(cookie(TenantSession.token(claims(%{"purpose" => "confirm"}))))
    end

    test "missing sub" do
      assert_refused(cookie(TenantSession.token(claims(%{drop: ["sub"]}))))
    end

    test "non-UUID sub" do
      assert_refused(cookie(TenantSession.token(claims(%{"sub" => "user?id=abc"}))))
    end

    test "non-UUID org_id" do
      assert_refused(cookie(TenantSession.token(claims(%{"org_id" => "not-a-uuid"}))))
    end

    test "missing org_id" do
      assert_refused(cookie(TenantSession.token(claims(%{drop: ["org_id"]}))))
    end

    test "role viewer (an app role only from contract v3, K17)" do
      assert_refused(cookie(TenantSession.token(claims(%{"role" => "viewer"}))))
    end

    test "role superuser" do
      assert_refused(cookie(TenantSession.token(claims(%{"role" => "superuser"}))))
    end

    test "a garbage token" do
      assert_refused(cookie("not.a.jwt"))
    end

    test "aud mismatch when :jwt_audience is set" do
      Application.put_env(:ehs_enforcement, :jwt_audience, "enforcement")
      on_exit(fn -> Application.put_env(:ehs_enforcement, :jwt_audience, nil) end)

      assert_refused(cookie(TenantSession.token(claims(%{"aud" => "~> 4.15"}))))
      refute cookie(TenantSession.token(claims(%{"aud" => "enforcement"}))).halted
    end
  end

  describe "the header decides alone" do
    test "a Basic header with a valid cookie is refused" do
      conn =
        build_conn(:get, "/api/test")
        |> put_req_header("authorization", "Basic eDp5")
        |> TenantSession.with_session(TenantSession.token())
        |> run()

      assert_refused(conn)
    end

    test "a junk Bearer header with a valid cookie is refused" do
      conn =
        build_conn(:get, "/api/test")
        |> put_req_header("authorization", "Bearer junk")
        |> TenantSession.with_session(TenantSession.token())
        |> run()

      assert_refused(conn)
    end
  end

  describe "RequireOrigin on unsafe methods (pass rule 2)" do
    test "a cookie POST with no Origin is 403" do
      conn = cookie(TenantSession.token(), :post)
      assert conn.halted and conn.status == 403
    end

    test "a cookie POST from a foreign Origin is 403" do
      conn =
        build_conn(:post, "/api/test")
        |> put_req_header("origin", "https://evil.sertantai.com")
        |> TenantSession.with_session(TenantSession.token())
        |> run()

      assert conn.halted and conn.status == 403
    end

    test "a cookie POST from the frontend's own Origin passes" do
      conn =
        build_conn(:post, "/api/test")
        |> put_req_header("origin", "http://localhost:5174")
        |> TenantSession.with_session(TenantSession.token())
        |> run()

      refute conn.halted
    end

    test "a header-authenticated POST with no Origin passes" do
      refute header("Bearer " <> TenantSession.token(), :post).halted
    end

    test "GET is never checked" do
      refute cookie(TenantSession.token(), :get).halted
    end
  end
end
