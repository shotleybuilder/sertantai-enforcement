defmodule EhsEnforcementWeb.Api.ElectricProxyControllerTest do
  @moduledoc """
  The authenticated Electric shape proxy (step 7, D1/D2; pass rule 6). Electric
  is a `Req.Test` stub that records the upstream request. The tenant cases need
  the tenant build; the admin cases run in the admin build.
  """
  use EhsEnforcementWeb.ConnCase, async: false

  alias EhsEnforcement.TenantSession

  @stub EhsEnforcementWeb.Api.ElectricProxyController
  @path "/api/electric/v1/shape"

  # Records the upstream request and answers with `status`, `headers`, `body`.
  defp electric(status \\ 200, headers \\ [], body \\ "[]") do
    test = self()

    Req.Test.stub(@stub, fn conn ->
      send(test, {:upstream, conn.request_path, conn.query_string})

      Enum.reduce(headers, conn, fn {k, v}, acc -> Plug.Conn.put_resp_header(acc, k, v) end)
      |> Plug.Conn.send_resp(status, body)
    end)
  end

  defp upstream_query do
    assert_received {:upstream, "/v1/shape", query}
    URI.decode_query(query)
  end

  describe "tenant image" do
    @describetag :tenant_only

    setup %{conn: conn} do
      TenantSession.install!()
      %{conn: TenantSession.with_session(conn)}
    end

    test "no session is 401, and Electric is never called" do
      electric()
      conn = get(build_conn(), @path, %{"table" => "cases", "offset" => "-1"})

      assert conn.status == 401
      refute_received {:upstream, _, _}
    end

    test "a shape streams through, with the server secret and only Electric's params", %{
      conn: conn
    } do
      electric(200, [{"electric-handle", "h1"}, {"electric-offset", "0_0"}], ~s([{"a":1}]))

      query =
        "table=cases&offset=-1&where=" <>
          URI.encode_www_form("agency_id = $1") <>
          "&params[1]=abc&columns=id,name&handle=h0&live=true&cursor=9&replica=full" <>
          "&expired_handle=h-old&log=changes_only&live_sse=false" <>
          "&secret=client-guess&api_secret=x&foo=bar"

      conn = get(conn, @path <> "?" <> query)

      assert conn.status == 200
      assert conn.resp_body == ~s([{"a":1}])
      assert get_resp_header(conn, "electric-handle") == ["h1"]
      assert get_resp_header(conn, "electric-offset") == ["0_0"]

      sent = upstream_query()
      assert sent["secret"] == "test-secret"
      refute Map.has_key?(sent, "api_secret")
      refute Map.has_key?(sent, "foo")
      assert sent["table"] == "cases"
      assert sent["where"] == "agency_id = $1"
      assert sent["params[1]"] == "abc"

      for key <- ~w(columns offset handle live cursor replica expired_handle log live_sse) do
        assert Map.has_key?(sent, key), key
      end
    end

    test "every published table is allowed", %{conn: conn} do
      for table <- ~w(cases notices offenders offences legislation agencies) do
        electric()
        assert get(conn, @path, %{"table" => table, "offset" => "-1"}).status == 200, table
      end
    end

    test "refused with 400 before Electric is called", %{conn: conn} do
      electric()

      for params <- [
            %{"table" => "users"},
            %{"table" => "workbench.cases"},
            %{"table" => "public.cases"},
            %{"offset" => "-1"},
            %{"table" => "cases", "where" => "1=1; DROP TABLE cases"},
            %{"table" => "cases", "where" => String.duplicate("a", 2_001)}
          ] do
        conn = get(conn, @path, params)
        assert conn.status == 400, inspect(params)
        assert %{"success" => false} = Jason.decode!(conn.resp_body)
      end

      conn = get(conn, @path <> "?table=cases&table=notices")
      assert conn.status == 400

      refute_received {:upstream, _, _}
    end

    test "a where with text that looks like SQL words is forwarded (no keyword list)", %{
      conn: conn
    } do
      electric()
      where = "offender_name ILIKE '%Selecta Ltd%'"

      assert get(conn, @path, %{"table" => "offenders", "where" => where}).status == 200
      assert upstream_query()["where"] == where
    end

    test "cache-control is made private and vary is set", %{conn: conn} do
      electric(200, [{"cache-control", "public, max-age=60"}, {"etag", "\"e1\""}])
      conn = get(conn, @path, %{"table" => "cases", "offset" => "-1"})

      assert get_resp_header(conn, "cache-control") == ["private, max-age=60"]
      assert get_resp_header(conn, "vary") == ["cookie, authorization"]
      assert get_resp_header(conn, "etag") == ["\"e1\""]
    end

    test "only Electric's headers pass through", %{conn: conn} do
      electric(200, [{"set-cookie", "x=1"}, {"x-internal", "y"}, {"electric-schema", "{}"}])
      conn = get(conn, @path, %{"table" => "cases", "offset" => "-1"})

      assert get_resp_header(conn, "set-cookie") == []
      assert get_resp_header(conn, "x-internal") == []
      assert get_resp_header(conn, "electric-schema") == ["{}"]
    end

    test "an empty long-poll relays its status and headers", %{conn: conn} do
      electric(204, [{"electric-up-to-date", ""}, {"electric-cursor", "42"}], "")
      conn = get(conn, @path, %{"table" => "cases", "live" => "true", "offset" => "0_0"})

      assert conn.status == 204
      assert get_resp_header(conn, "electric-cursor") == ["42"]
    end

    test "Electric's own errors are relayed (409 must-refetch)", %{conn: conn} do
      electric(409, [{"electric-handle", "h2"}], ~s([{"headers":{"control":"must-refetch"}}]))
      conn = get(conn, @path, %{"table" => "cases", "handle" => "h1", "offset" => "0_0"})

      assert conn.status == 409
      assert get_resp_header(conn, "electric-handle") == ["h2"]
    end

    test "an unreachable Electric is a fixed 502 that leaks neither secret nor host", %{
      conn: conn
    } do
      Req.Test.stub(@stub, &Req.Test.transport_error(&1, :econnrefused))
      conn = get(conn, @path, %{"table" => "cases", "offset" => "-1"})

      assert conn.status == 502

      assert Jason.decode!(conn.resp_body) == %{
               "success" => false,
               "error" => "electric unavailable"
             }

      refute conn.resp_body =~ "test-secret"
      refute conn.resp_body =~ "electric.test"
    end

    test "a client that goes away mid long-poll doesn't crash the request", %{conn: conn} do
      Req.Test.stub(@stub, fn _conn ->
        raise Bandit.TransportError, message: "closed", error: :closed
      end)

      conn = get(conn, @path, %{"table" => "cases", "live" => "true", "offset" => "0_0"})
      assert conn.state == :sent
    end

    test "with Electric unconfigured it's a 502", %{conn: conn} do
      secret = Application.get_env(:ehs_enforcement, :electric_secret)
      Application.put_env(:ehs_enforcement, :electric_secret, nil)
      on_exit(fn -> Application.put_env(:ehs_enforcement, :electric_secret, secret) end)

      assert get(conn, @path, %{"table" => "cases"}).status == 502
    end
  end

  describe "admin image" do
    setup do
      login = Application.get_env(:ehs_enforcement, :admin_stand_in_login)
      on_exit(fn -> Application.put_env(:ehs_enforcement, :admin_stand_in_login, login) end)
      :ok
    end

    test "the stand-in admin gets the shape", %{conn: conn} do
      electric()
      assert get(conn, @path, %{"table" => "agencies", "offset" => "-1"}).status == 200
      assert upstream_query()["secret"] == "test-secret"
    end

    test "with no admin actor it's 403", %{conn: conn} do
      Application.put_env(:ehs_enforcement, :admin_stand_in_login, nil)
      electric()

      assert json_response(get(conn, @path, %{"table" => "agencies"}), 403) ==
               %{"success" => false, "error" => "forbidden"}

      refute_received {:upstream, _, _}
    end

    test "CORS exposes Electric's headers to the dev frontends", %{conn: conn} do
      electric()

      conn =
        conn
        |> put_req_header("origin", "http://localhost:5179")
        |> get(@path, %{"table" => "agencies", "offset" => "-1"})

      [exposed] = get_resp_header(conn, "access-control-expose-headers")
      assert exposed =~ "electric-handle"
      assert exposed =~ "electric-offset"
      assert exposed =~ "electric-schema"
    end
  end
end
