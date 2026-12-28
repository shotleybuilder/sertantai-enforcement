defmodule EhsEnforcementWeb.Api.DashboardControllerTest do
  @moduledoc """
  `GET /api/public/dashboard/stats` passes the metrics' per-agency all-time
  figures through, and lists notices dated only by `notice_date` (FRA, SEPA) in
  the recent activity (session 2026-12-28-tenant-dashboard-agencies). Admin
  image: the metrics are refreshed into `workbench`, which it reads.
  """
  use EhsEnforcementWeb.ConnCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Metrics

  test "agency_stats carry the all-time keys; a notice_date-only notice is recent activity",
       %{conn: conn} do
    agency = agency()
    offender = offender()
    _case = case_for(agency, offender)

    {:ok, _} =
      Enforcement.create_notice(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: "DATE-ONLY-1",
          notice_date: Date.add(Date.utc_today(), -2)
        },
        actor: test_actor()
      )

    {:ok, _} = Metrics.refresh_all_metrics(:automation)

    body = json_response(get(conn, "/api/public/dashboard/stats?period=year"), 200)

    [stat] = Enum.filter(body["agency_stats"], &(&1["agency_id"] == agency.id))
    assert stat["agency_code"] == to_string(agency.code)
    assert stat["all_case_count"] == 1
    assert stat["all_notice_count"] == 1
    assert stat["latest_notice_date"] == Date.to_iso8601(Date.add(Date.utc_today(), -2))
    assert Map.has_key?(stat, "all_total_fines")
    assert Map.has_key?(stat, "latest_case_date")

    assert body["stats"]["recent_notices"] == 1
    assert Enum.any?(body["recent_activity"], &(&1["regulator_id"] == "DATE-ONLY-1"))
  end
end
