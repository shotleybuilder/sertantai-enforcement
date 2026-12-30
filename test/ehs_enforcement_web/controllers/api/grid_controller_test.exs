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

    test "offenders, offences and legislation leave out archived rows", ctx do
      %{offender: live, legislation: act, offence: offence} = others!(ctx)

      assert Enum.sort(ids(flat(ctx.conn, "offenders"))) == Enum.sort([live.id, ctx.offender.id])
      assert ids(flat(ctx.conn, "offences")) == [offence.id]
      assert ids(flat(ctx.conn, "legislation")) == [act.id]
    end

    test "totals are tagged by release: 304 on a match", ctx do
      rows!(ctx)
      conn = get(ctx.conn, "/api/grid/cases/totals", d: d(%{}))
      assert %{"count" => 2, "sums" => %{"offence_fine" => 2000}} = json_response(conn, 200)
      [tag] = get_resp_header(conn, "etag")

      again =
        ctx.conn
        |> put_req_header("if-none-match", tag)
        |> get("/api/grid/cases/totals", d: d(%{}))

      assert again.status == 304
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

    test "offenders' totals count live cases and notices only, and sort and filter", ctx do
      %{offender: busy} = others!(ctx)
      quiet = offender("Quiet Ltd")

      by_fines =
        flat(ctx.conn, "offenders", %{
          "sorting" => [%{"column" => "total_fines", "direction" => "desc"}]
        })

      assert ids(by_fines) == [busy.id, ctx.offender.id, quiet.id]

      [row | _] = json_response(by_fines, 200)["rows"]
      assert %{"total_cases" => 2, "total_notices" => 1, "total_fines" => 2000} = row

      some =
        flat(ctx.conn, "offenders", %{"filters" => [leaf("total_cases", "greater_than", "1")]})

      assert ids(some) == [busy.id]

      count =
        ctx.conn
        |> get("/api/grid/offenders/count",
          d: d(%{"filters" => [leaf("total_notices", "equals", "0")]})
        )
        |> json_response(200)

      assert count == %{"count" => 2}

      groups =
        ctx.conn
        |> get("/api/grid/offenders/groupSummary",
          d: d(%{"grouping" => [%{"column" => "total_cases"}]})
        )
        |> json_response(200)

      assert groups["rows"] |> Enum.map(& &1["total_cases"]) |> Enum.sort() == [0, 1, 2]
    end

    test "offences carry their parent, severity and legislation title", ctx do
      %{offence: offence, legislation: act} = others!(ctx)

      {:ok, notice} =
        EhsEnforcement.Enforcement.create_notice(
          %{
            agency_id: ctx.agency.id,
            offender_id: ctx.offender.id,
            regulator_id: "GRID-N-OFF",
            regulator_ref_number: "REF-9"
          },
          actor: test_actor()
        )

      on_notice = offence_for(%{notice_id: notice.id, fine: Decimal.new("20000")}, act, 2)

      rows =
        ctx.conn
        |> flat("offences", %{"sorting" => [%{"column" => "sequence_number"}]})
        |> json_response(200)
        |> Map.fetch!("rows")
        |> Enum.map(
          &Map.take(&1, ~w(id parent_type parent_reference severity_category legislation_title))
        )

      assert rows == [
               %{
                 "id" => offence.id,
                 "parent_type" => "Case",
                 "parent_reference" => "GRID-REF-1",
                 "severity_category" => "Medium",
                 "legislation_title" => "Grid Test Act"
               },
               %{
                 "id" => on_notice.id,
                 "parent_type" => "Notice",
                 "parent_reference" => "REF-9",
                 "severity_category" => "High",
                 "legislation_title" => "Grid Test Act"
               }
             ]

      high =
        flat(ctx.conn, "offences", %{"filters" => [leaf("severity_category", "equals", "High")]})

      assert ids(high) == [on_notice.id]
    end

    test "legislation filters on its stored columns", ctx do
      %{legislation: act} = others!(ctx)
      legislation("Old Act", 1974)

      conn =
        flat(ctx.conn, "legislation", %{"filters" => [leaf("legislation_year", "equals", "2001")]})

      assert ids(conn) == [act.id]
    end

    test "totals count and sum the live rows the filters and search select", ctx do
      rows!(ctx)
      costly!(ctx, "GRID-T-1", "250.50", "80")
      costly!(ctx, "GRID-T-2", "100", nil)

      totals = fn descriptor ->
        ctx.conn |> get("/api/grid/cases/totals", d: d(descriptor)) |> json_response(200)
      end

      assert totals.(%{}) == %{
               "count" => 4,
               "sums" => %{"offence_fine" => 2350.5, "offence_costs" => 80}
             }

      assert totals.(%{"filters" => [leaf("regulator_id", "starts_with", "GRID-T")]}) == %{
               "count" => 2,
               "sums" => %{"offence_fine" => 350.5, "offence_costs" => 80}
             }

      either = %{
        "filters" => [
          leaf("regulator_id", "equals", "GRID-T-2"),
          leaf("regulator_id", "equals", "GRID-C-1")
        ],
        "filterLogic" => "or"
      }

      assert %{"count" => 2, "sums" => %{"offence_fine" => 1100}} = totals.(either)

      assert %{"count" => 1, "sums" => %{"offence_costs" => 80}} =
               totals.(%{"globalSearch" => "grid-t-1"})

      assert %{"count" => 0, "sums" => %{"offence_fine" => 0}} =
               totals.(%{"filters" => [leaf("regulator_id", "equals", "none")]})
    end

    test "legislation_ids selects the cases and notices that cite one law, as ?legislation= sends it",
         ctx do
      %{cases: [cited, other], notice: notice} = rows!(ctx)
      act = legislation("Cited Act", 2001)
      elsewhere = legislation("Other Act", 1999)
      offence_for(%{case_id: cited.id}, act, 1)
      offence_for(%{case_id: cited.id}, act, 2)
      offence_for(%{case_id: other.id}, elsewhere, 1)
      # An archived offence doesn't count.
      %{case_id: other.id} |> offence_for(act, 2) |> archive!()
      offence_for(%{notice_id: notice.id}, act, 1)

      cites = fn id -> %{"filters" => [leaf("legislation_ids", "jsonb_has_key", id)]} end

      assert ids(flat(ctx.conn, "cases", cites.(act.id))) == [cited.id]
      assert ids(flat(ctx.conn, "cases", cites.(elsewhere.id))) == [other.id]
      assert ids(flat(ctx.conn, "notices", cites.(act.id))) == [notice.id]
      assert ids(flat(ctx.conn, "notices", cites.(elsewhere.id))) == []

      totals =
        ctx.conn |> get("/api/grid/cases/totals", d: d(cites.(act.id))) |> json_response(200)

      assert %{"count" => 1, "sums" => %{"offence_fine" => 1000}} = totals

      row =
        ctx.conn
        |> flat("cases", cites.(act.id))
        |> json_response(200)
        |> Map.fetch!("rows")
        |> hd()

      assert row["legislation_ids"] == [act.id]
    end

    test "global search leaves out unsearched columns (legislation_ids)", ctx do
      %{cases: [cited, _]} = rows!(ctx)
      act = legislation("Searched Act", 2001)
      offence_for(%{case_id: cited.id}, act, 1)

      assert ids(flat(ctx.conn, "cases", %{"globalSearch" => act.id})) == []

      assert ids(
               flat(ctx.conn, "cases", %{
                 "globalSearch" => act.id,
                 "searchColumns" => ["legislation_ids"]
               })
             ) == [cited.id]
    end

    test "a grid with no totals answers the count alone", ctx do
      rows!(ctx)
      conn = get(ctx.conn, "/api/grid/notices/totals", d: d(%{}))
      assert json_response(conn, 200) == %{"count" => 1, "sums" => %{}}
      assert get_resp_header(conn, "cache-control") == ["no-store"]
    end

    test "totals reject a column outside the allowlist", %{conn: conn} do
      conn =
        get(conn, "/api/grid/cases/totals",
          d: d(%{"filters" => [leaf("archived_at", "is_not_empty", nil)]})
        )

      assert %{"error" => %{"code" => "unknown_column"}} = json_response(conn, 400)
    end

    test "introspect types the computed columns", %{conn: conn} do
      types = fn grid ->
        conn
        |> get("/api/grid/#{grid}/introspect")
        |> json_response(200)
        |> Map.fetch!("columns")
        |> Map.new(&{&1["name"], &1["dataType"]})
      end

      assert %{"total_cases" => "number", "total_fines" => "number", "name" => "text"} =
               types.("offenders")

      assert %{"severity_category" => "text", "fine" => "number"} = types.("offences")
      refute Map.has_key?(types.("offenders"), "archived_at")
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
      for path <- ["/api/grid/scrapes/flat", "/api/grid/agencies/count", "/api/grid/cases/drop"] do
        assert %{"error" => %{"code" => "not_found"}} = json_response(get(conn, path), 404)
      end
    end
  end

  # A busy offender with two live cases (one with an offence), a live
  # notice and archived ones of each; the setup's offender with one case; an
  # archived offender, legislation and offence.
  defp others!(%{agency: agency, offender: other}) do
    busy = offender("Busy Ltd")
    case_for(agency, other, "GRID-O-OTHER")

    {:ok, first} =
      EhsEnforcement.Enforcement.create_case(
        %{
          agency_id: agency.id,
          offender_id: busy.id,
          regulator_id: "GRID-O-1",
          case_reference: "GRID-REF-1",
          offence_fine: Decimal.new("1000.00")
        },
        actor: test_actor()
      )

    case_for(agency, busy, "GRID-O-2")
    agency |> case_for(busy, "GRID-O-ARCHIVED") |> archive!()
    notice_for(agency, busy, "GRID-O-N")
    agency |> notice_for(busy, "GRID-O-N-ARCHIVED") |> archive!()
    "Gone Ltd" |> offender() |> archive!()

    act = legislation("Grid Test Act", 2001)
    "Repealed Act" |> legislation(1990) |> archive!()
    offence = offence_for(%{case_id: first.id, fine: Decimal.new("5000")}, act, 1)
    %{case_id: first.id} |> offence_for(act, 9) |> archive!()

    %{offender: busy, legislation: act, offence: offence}
  end

  defp costly!(%{agency: agency, offender: offender}, regulator_id, fine, costs) do
    {:ok, case_record} =
      EhsEnforcement.Enforcement.create_case(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: regulator_id,
          offence_fine: Decimal.new(fine),
          offence_costs: costs && Decimal.new(costs)
        },
        actor: test_actor()
      )

    case_record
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
