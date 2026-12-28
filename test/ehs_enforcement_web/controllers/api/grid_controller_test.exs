defmodule EhsEnforcementWeb.Api.GridControllerTest do
  @moduledoc """
  `GET /api/grid/:grid/:kind`: cases and notices over GridLite's HTTP
  protocol (session 2026-12-28, gridlite for cases and notices, pass rule 2).
  The tenant cases run in the tenant build (a hub session, `public`, the
  release tag); the admin cases in the admin build (`workbench`, `no-store`).
  The protocol itself is `Grid.ConformanceTest`'s.
  """
  use EhsEnforcementWeb.ConnCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement.Metrics
  alias EhsEnforcement.TenantSession

  setup do
    agency = agency()
    offender = offender()
    %{agency: agency, offender: offender}
  end

  defp d(descriptor), do: descriptor |> Jason.encode!() |> Base.url_encode64(padding: false)

  defp flat(conn, grid, descriptor \\ %{}),
    do: get(conn, "/api/grid/#{grid}/flat", d: d(Map.merge(%{"pageSize" => 25}, descriptor)))

  defp ids(conn), do: conn |> json_response(200) |> Map.fetch!("rows") |> Enum.map(& &1["id"])

  # Two live cases and an archived one; a live notice and an archived one.
  defp rows!(%{agency: agency, offender: offender}) do
    live = for i <- 1..2, do: case_for(agency, offender, "GRID-C-#{i}")
    agency |> case_for(offender, "GRID-C-ARCHIVED") |> archive!()
    notice = notice_for(agency, offender, "GRID-N-1")
    agency |> notice_for(offender, "GRID-N-ARCHIVED") |> archive!()
    %{cases: live, notice: notice}
  end

  describe "tenant image" do
    @describetag :tenant_only

    setup %{conn: conn} do
      TenantSession.install!()
      %{conn: TenantSession.with_session(conn)}
    end

    test "no session is 401" do
      assert flat(build_conn(), "cases").status == 401
      assert get(build_conn(), "/api/grid/notices/introspect").status == 401
    end

    test "cases and notices leave out archived rows", ctx do
      %{cases: cases, notice: notice} = rows!(ctx)

      assert Enum.sort(ids(flat(ctx.conn, "cases"))) == cases |> Enum.map(& &1.id) |> Enum.sort()
      assert ids(flat(ctx.conn, "notices")) == [notice.id]

      count = get(ctx.conn, "/api/grid/cases/count", d: d(%{}))
      assert json_response(count, 200) == %{"count" => 2}
    end

    test "the release tag and a hash of the request: 304 on a match, a new tag after a publish",
         ctx do
      rows!(ctx)
      conn = flat(ctx.conn, "cases")
      [tag] = get_resp_header(conn, "etag")
      assert tag =~ ~r/^"r0-[0-9a-f]{16}"$/
      assert get_resp_header(conn, "cache-control") == ["private, no-cache"]

      for match <- [tag, "W/" <> tag] do
        again = ctx.conn |> put_req_header("if-none-match", match) |> flat("cases")
        assert again.status == 304
      end

      [other] = get_resp_header(flat(ctx.conn, "cases", %{"page" => 1}), "etag")
      refute other == tag

      {:ok, _} = Metrics.refresh_all_metrics(:automation)
      stale = ctx.conn |> put_req_header("if-none-match", tag) |> flat("cases")
      assert stale.status == 200
    end
  end

  describe "admin image" do
    test "reads workbench, with no-store and no tag", ctx do
      %{cases: cases} = rows!(ctx)
      conn = flat(ctx.conn, "cases", %{"sorting" => [%{"column" => "regulator_id"}]})

      assert ids(conn) == Enum.map(cases, & &1.id)
      assert get_resp_header(conn, "cache-control") == ["no-store"]
      assert get_resp_header(conn, "etag") == []
    end

    test "values go as the protocol sends them: uuids and dates as text, money as numbers",
         ctx do
      rows!(ctx)

      [row | _] =
        ctx.conn
        |> flat("cases", %{"filters" => [leaf("regulator_id", "equals", "GRID-C-1")]})
        |> json_response(200)
        |> Map.fetch!("rows")

      assert row["agency_id"] == ctx.agency.id
      assert row["offender_id"] == ctx.offender.id
      assert row["offence_fine"] == 1000
      assert row["offence_action_date"] == Date.to_iso8601(Date.utc_today())
    end

    test "a filter on the agency, as the ?agency= link sends it", ctx do
      rows!(ctx)
      other = agency(:ea)
      case_for(other, ctx.offender, "GRID-C-EA")

      conn = flat(ctx.conn, "cases", %{"filters" => [leaf("agency_id", "equals", ctx.agency.id)]})
      assert length(ids(conn)) == 2
    end

    test "notices' date is whichever date the notice has: sorted, filtered and grouped", ctx do
      fra = dated_notice!(ctx, "GRID-N-FRA", %{notice_date: ~D[2026-11-02]})
      hse = dated_notice!(ctx, "GRID-N-HSE", %{offence_action_date: ~D[2026-12-01]})
      old = dated_notice!(ctx, "GRID-N-OLD", %{offence_action_date: ~D[2020-05-05]})

      newest =
        flat(ctx.conn, "notices", %{"sorting" => [%{"column" => "date", "direction" => "desc"}]})

      assert ids(newest) == [hse.id, fra.id, old.id]

      [row | _] = json_response(newest, 200)["rows"]
      assert row["date"] == "2026-12-01"
      assert row["notice_date"] == nil

      since = flat(ctx.conn, "notices", %{"filters" => [leaf("date", "is_after", "2026-01-01")]})
      assert Enum.sort(ids(since)) == Enum.sort([hse.id, fra.id])

      groups =
        ctx.conn
        |> get("/api/grid/notices/groupSummary", d: d(%{"grouping" => [%{"column" => "date"}]}))
        |> json_response(200)

      assert Enum.map(groups["rows"], & &1["date"]) == ["2020-05-05", "2026-11-02", "2026-12-01"]
    end

    test "introspect lists only the allowlisted columns, with the page cap", %{conn: conn} do
      body = conn |> get("/api/grid/notices/introspect") |> json_response(200)

      assert body["maxPageSize"] == 500
      assert "notice_date" in body["allowedColumns"]
      refute "archived_at" in body["allowedColumns"]
      refute "notice_body" in body["allowedColumns"]

      assert %{"name" => "date", "dataType" => "date"} in Enum.map(
               body["columns"],
               &Map.take(&1, ["name", "dataType"])
             )
    end

    test "a column outside the allowlist is 400 unknown_column", %{conn: conn} do
      for field <- ["archived_at", "notice_body", ~s(id"; DROP TABLE notices; --)] do
        conn = flat(conn, "notices", %{"filters" => [leaf(field, "equals", "x")]})
        assert %{"error" => %{"code" => "unknown_column"}} = json_response(conn, 400)
        assert get_resp_header(conn, "cache-control") == ["no-store"]
      end
    end

    test "a page over the cap is 400 page_size_too_large", %{conn: conn} do
      conn = flat(conn, "notices", %{"pageSize" => 501})
      assert %{"error" => %{"code" => "page_size_too_large"}} = json_response(conn, 400)
    end

    test "an unknown grid or kind is 404", %{conn: conn} do
      for path <- ["/api/grid/offenders/flat", "/api/grid/agencies/count", "/api/grid/cases/drop"] do
        assert %{"error" => %{"code" => "not_found"}} = json_response(get(conn, path), 404)
      end
    end
  end

  defp dated_notice!(%{agency: agency, offender: offender}, regulator_id, dates) do
    {:ok, notice} =
      EhsEnforcement.Enforcement.create_notice(
        Map.merge(
          %{agency_id: agency.id, offender_id: offender.id, regulator_id: regulator_id},
          dates
        ),
        actor: test_actor()
      )

    notice
  end

  defp leaf(field, operator, value),
    do: %{"field" => field, "operator" => operator, "value" => value}
end
