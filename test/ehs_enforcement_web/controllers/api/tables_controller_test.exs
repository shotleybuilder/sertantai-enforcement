defmodule EhsEnforcementWeb.Api.TablesControllerTest do
  @moduledoc """
  `GET /api/tables/:table` and `GET /api/notices`, the HTTP loads that replace
  Electric (session 2026-12-04, HTTP loads, pass rules 2 and 3). The tenant
  cases run in the tenant build (they read `public` and carry the release tag);
  the admin cases run in the admin build (`workbench`, `no-store`).
  """
  use EhsEnforcementWeb.ConnCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Metrics
  alias EhsEnforcement.TenantSession
  alias EhsEnforcementWeb.Api.{JsonStream, NoticeSearch, ReleaseTag}

  setup do
    Application.put_env(:ehs_enforcement, :table_chunk_size, 2)
    Application.put_env(:ehs_enforcement, :notices_cap, 3)

    on_exit(fn ->
      Application.delete_env(:ehs_enforcement, :table_chunk_size)
      Application.delete_env(:ehs_enforcement, :notices_cap)
    end)

    agency = agency()
    offender = offender()
    %{agency: agency, offender: offender}
  end

  defp notice!(agency, offender, regulator_id, attrs) do
    {:ok, notice} =
      Enforcement.create_notice(
        Map.merge(
          %{agency_id: agency.id, offender_id: offender.id, regulator_id: regulator_id},
          attrs
        ),
        actor: test_actor()
      )

    notice
  end

  defp cases!(agency, offender, n),
    do: for(i <- 1..n, do: case_for(agency, offender, "TAB-C-#{i}"))

  defp ids(rows), do: rows |> Enum.map(& &1["id"]) |> Enum.sort()

  # Two live cases (£1,000 each), one archived, and one notice for the offender.
  defp totals!(agency, offender) do
    cases!(agency, offender, 2)
    agency |> case_for(offender, "TAB-C-ARCHIVED") |> archive!()
    notice!(agency, offender, "TAB-N-1", %{notice_date: Date.utc_today()})
  end

  defp assert_totals(rows, offender) do
    row = Enum.find(rows, &(&1["id"] == offender.id))
    assert row["total_cases"] == 2
    assert row["total_notices"] == 1
    assert Decimal.equal?(Decimal.new(row["total_fines"]), Decimal.new("2000.00"))
  end

  describe "tenant image" do
    @describetag :tenant_only

    setup %{conn: conn} do
      TenantSession.install!()
      %{conn: TenantSession.with_session(conn)}
    end

    test "a table comes whole, across chunk boundaries, with every attribute", ctx do
      cases = cases!(ctx.agency, ctx.offender, 5)

      conn = get(ctx.conn, "/api/tables/cases")
      rows = json_response(conn, 200)

      assert ids(rows) == cases |> Enum.map(& &1.id) |> Enum.sort()

      names =
        Enforcement.Case |> Ash.Resource.Info.attributes() |> Enum.map(&to_string(&1.name))

      assert rows |> hd() |> Map.keys() |> Enum.sort() == Enum.sort(names)

      for table <- ~w(offenders offences legislation) do
        assert is_list(json_response(get(ctx.conn, "/api/tables/#{table}"), 200)), table
      end
    end

    test "offenders carry their real totals", ctx do
      totals!(ctx.agency, ctx.offender)
      assert_totals(json_response(get(ctx.conn, "/api/tables/offenders"), 200), ctx.offender)
    end

    test "notices, agencies and unknown tables aren't served whole", %{conn: conn} do
      for table <- ~w(notices agencies metrics nope) do
        assert get(conn, "/api/tables/#{table}").status == 404, table
      end
    end

    test "no session is 401" do
      assert get(build_conn(), "/api/tables/cases").status == 401
      assert get(build_conn(), "/api/notices").status == 401
    end

    test "the release tag: 304 on a strong or weak match, and a new tag after a publish", ctx do
      cases!(ctx.agency, ctx.offender, 1)

      conn = get(ctx.conn, "/api/tables/cases")
      assert [~s("r0")] = get_resp_header(conn, "etag")
      assert get_resp_header(conn, "cache-control") == ["private, no-cache"]
      assert get_resp_header(conn, "vary") == ["cookie, authorization"]

      for tag <- [~s("r0"), ~s(W/"r0"), ~s("other", W/"r0")] do
        again = ctx.conn |> put_req_header("if-none-match", tag) |> get("/api/tables/cases")
        assert again.status == 304, tag
        assert again.resp_body == ""
      end

      {:ok, _} = Metrics.refresh_all_metrics(:automation)
      [new] = get_resp_header(get(ctx.conn, "/api/tables/cases"), "etag")
      refute new == ~s("r0")

      stale = ctx.conn |> put_req_header("if-none-match", ~s("r0")) |> get("/api/tables/cases")
      assert stale.status == 200

      fresh = ctx.conn |> put_req_header("if-none-match", new) |> get("/api/notices")
      assert fresh.status == 304
    end

    test "notices: the default window is the last 365 days", ctx do
      today = Date.utc_today()
      recent = notice!(ctx.agency, ctx.offender, "N-NEW", %{notice_date: Date.add(today, -30)})
      _old = notice!(ctx.agency, ctx.offender, "N-OLD", %{notice_date: Date.add(today, -400)})

      body = json_response(get(ctx.conn, "/api/notices"), 200)
      assert %{"count" => 1, "capped" => false, "rows" => [row]} = body
      assert row["id"] == recent.id
    end

    test "notices: each filter, combined, and q across four fields", ctx do
      Application.put_env(:ehs_enforcement, :notices_cap, 10)
      ea = agency(:ea)
      d = ~D[2020-06-01]

      a =
        notice!(ctx.agency, ctx.offender, "ASBESTOS-1", %{
          notice_date: d,
          offence_action_type: "Improvement Notice"
        })

      b =
        notice!(ctx.agency, ctx.offender, "N-2", %{
          notice_date: ~D[2021-01-01],
          notice_body: "Remove ASBESTOS lagging"
        })

      c = notice!(ea, ctx.offender, "N-3", %{notice_date: d, offence_breaches: "asbestos regs"})
      e = notice!(ea, ctx.offender, "N-4", %{notice_date: d, regulator_ref_number: "x-AsBeStOs"})
      _f = notice!(ea, ctx.offender, "N-5", %{notice_date: d, notice_body: "scaffold"})

      search = fn params ->
        ctx.conn
        |> get("/api/notices", params)
        |> json_response(200)
        |> Map.fetch!("rows")
        |> ids()
      end

      assert search.(%{"q" => "asbestos"}) == Enum.sort([a.id, b.id, c.id, e.id])
      assert search.(%{"q" => "asbestos", "agency" => ea.id}) == Enum.sort([c.id, e.id])
      assert search.(%{"type" => "Improvement Notice"}) == [a.id]
      assert search.(%{"from" => "2021-01-01"}) == [b.id]
      assert search.(%{"to" => "2020-12-31", "q" => "asb"}) == Enum.sort([a.id, c.id, e.id])
      assert search.(%{"q" => "%"}) == []
      assert search.(%{"q" => "_"}) == []
    end

    test "notices: over the cap gives the count and no rows", ctx do
      for i <- 1..4,
          do: notice!(ctx.agency, ctx.offender, "CAP-#{i}", %{notice_date: Date.utc_today()})

      assert %{"count" => 4, "capped" => true, "rows" => []} =
               json_response(get(ctx.conn, "/api/notices"), 200)

      assert %{"count" => 4, "capped" => true} =
               json_response(get(ctx.conn, "/api/notices", %{"to" => "2999-01-01"}), 200)

      assert %{"count" => 1, "capped" => false, "rows" => [_]} =
               json_response(get(ctx.conn, "/api/notices", %{"q" => "CAP-1"}), 200)
    end

    test "notices: bad params are 400", %{conn: conn} do
      for params <- [
            %{"from" => "2020-13-01"},
            %{"from" => "2021-01-01", "to" => "2020-01-01"},
            %{"agency" => "not-a-uuid"},
            %{"q" => String.duplicate("x", 201)},
            %{"type" => String.duplicate("x", 101)}
          ] do
        assert %{"error" => _} = json_response(get(conn, "/api/notices", params), 400)
      end
    end
  end

  describe "admin image" do
    test "a table reads workbench, with no-store and no tag", ctx do
      cases = cases!(ctx.agency, ctx.offender, 3)
      conn = get(ctx.conn, "/api/tables/cases")

      assert ids(json_response(conn, 200)) == cases |> Enum.map(& &1.id) |> Enum.sort()
      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert get_resp_header(conn, "etag") == []
    end

    test "offenders carry their real totals in the admin image too", ctx do
      totals!(ctx.agency, ctx.offender)
      assert_totals(json_response(get(ctx.conn, "/api/tables/offenders"), 200), ctx.offender)
    end

    test "notices search works in the admin image too", ctx do
      notice!(ctx.agency, ctx.offender, "ADM-1", %{notice_date: Date.utc_today()})
      assert %{"count" => 1} = json_response(get(ctx.conn, "/api/notices"), 200)
    end
  end

  describe "the parts" do
    @describetag :tenant

    test "a failure mid-stream propagates, so the response is never completed" do
      chunks =
        Stream.map([[%{a: 1}], [%{a: 2}]], fn
          [%{a: 2}] -> raise "boom"
          rows -> rows
        end)

      assert_raise RuntimeError, "boom", fn ->
        JsonStream.send(build_conn(), "[", chunks, "]")
      end
    end

    test "a publish during the stream aborts it" do
      assert_raise RuntimeError, ~r/published during/, fn ->
        JsonStream.send(build_conn(), "[", [[%{a: 1}]], "]", fn ->
          ReleaseTag.unchanged!(test_actor(), "r1")
        end)
      end
    end

    test "a stream joins its chunks into one JSON value" do
      conn = JsonStream.send(build_conn(), "[", [[%{a: 1}, %{a: 2}], [%{a: 3}]], "]")
      assert Jason.decode!(conn.resp_body) == [%{"a" => 1}, %{"a" => 2}, %{"a" => 3}]
    end

    test "the default window applies only with no filter, and lone bounds stay open" do
      today = ~D[2026-12-04]
      assert {:ok, %{from: ~D[2025-12-04], to: nil}} = NoticeSearch.parse(%{}, today)

      assert {:ok, %{from: ~D[2020-01-01], to: nil}} =
               NoticeSearch.parse(%{"from" => "2020-01-01"}, today)

      assert {:ok, %{from: nil, to: ~D[2020-01-01]}} =
               NoticeSearch.parse(%{"to" => "2020-01-01"}, today)

      assert {:ok, %{from: nil, q: "x"}} = NoticeSearch.parse(%{"q" => " x "}, today)
      assert {:ok, %{from: ~D[2025-12-04]}} = NoticeSearch.parse(%{"q" => "  "}, today)
    end
  end
end
