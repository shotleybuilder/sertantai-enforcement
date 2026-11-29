defmodule EhsEnforcement.Enforcement.ArchivalSqlTest do
  @moduledoc """
  The raw SQL that bypasses Ash's archive filter (session
  2026-11-29-admin-split-archival): metrics and the breaches summaries skip
  archived rows; the offender merge's update_all moves archived children too.
  """
  use EhsEnforcement.DataCase, async: false

  require Ash.Query
  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.{Case, Metrics}

  test "metrics counts exclude archived cases and notices" do
    agency = agency()
    offender = offender()
    case_for(agency, offender, "M-LIVE")
    archive!(case_for(agency, offender, "M-GONE"))
    notice_for(agency, offender, "MN-LIVE")
    archive!(notice_for(agency, offender, "MN-GONE"))

    {:ok, results} = Metrics.refresh_all_metrics(:admin)
    week = Enum.find(results, &(&1.period == :week and is_nil(&1.agency_id)))

    assert week.total_cases_count == 1
    assert week.total_notices_count == 1
    assert week.recent_cases_count == 1
    assert week.recent_notices_count == 1
  end

  test "computed_breaches_summary skips archived offences" do
    leg = legislation("Summary Act", 1990)
    case_record = case_for(agency(), offender())
    offence_for(%{case_id: case_record.id}, leg, 1)
    archive!(offence_for(%{case_id: case_record.id}, leg, 2))

    summary =
      Ash.load!(case_record, :computed_breaches_summary, actor: test_actor()).computed_breaches_summary

    assert summary =~ "Summary Act"
    refute summary =~ ";"
  end

  test "the offender merge moves archived children too" do
    agency = agency()
    master = offender("Merge Master Ltd")
    duplicate = offender("Merge Duplicate Ltd")
    archived_case = case_for(agency, duplicate, "MERGE-1")
    archive!(archived_case)

    assert {:ok, _} =
             Enforcement.sync_and_merge_offenders(master.id, [duplicate.id], actor: test_actor())

    assert read_archived(Case, archived_case.id).offender_id == master.id
  end
end
