defmodule EhsEnforcement.Enforcement.OffenderTotalsTest do
  @moduledoc """
  An offender's totals come from its live cases and notices (session
  `2026-11-28-offender-totals`): Ash aggregates, so no stored copy goes stale.
  """
  use EhsEnforcement.DataCase, async: true

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement.Offender

  @totals [:total_cases, :total_notices, :total_fines, :enforcement_count]

  test "counts live cases and notices, and sums the live cases' fines" do
    agency = agency()
    offender = offender()

    case_for(agency, offender, "TOT-C-1")
    case_for(agency, offender, "TOT-C-2")
    agency |> case_for(offender, "TOT-C-3") |> archive!()
    for i <- 1..3, do: notice_for(agency, offender, "TOT-N-#{i}")

    loaded = Ash.load!(offender, @totals, actor: test_actor())

    assert loaded.total_cases == 2
    assert loaded.total_notices == 3
    assert Decimal.equal?(loaded.total_fines, Decimal.new("2000.00"))
    assert loaded.enforcement_count == 5
  end

  test "an offender with nothing has zeros, not nils" do
    loaded = Ash.load!(offender("Nothing Yet Ltd"), @totals, actor: test_actor())

    assert {loaded.total_cases, loaded.total_notices, loaded.enforcement_count} == {0, 0, 0}
    assert Decimal.equal?(loaded.total_fines, 0)
  end

  test "an offender's totals follow a case added later" do
    agency = agency()
    offender = offender()
    case_for(agency, offender, "TOT-C-1")

    assert Ash.load!(offender, [:total_cases], actor: test_actor()).total_cases == 1

    case_for(agency, offender, "TOT-C-2")

    assert Ash.load!(offender, [:total_cases], actor: test_actor()).total_cases == 2
  end

  test "a merge's totals are the master's and the duplicate's together" do
    agency = agency()
    master = offender("Merge Master Ltd")
    duplicate = offender("Merge Duplicate Ltd")
    case_for(agency, master, "TOT-M-1")
    case_for(agency, duplicate, "TOT-D-1")
    notice_for(agency, duplicate, "TOT-D-N-1")

    assert {:ok, _} =
             EhsEnforcement.Enforcement.sync_and_merge_offenders(master.id, [duplicate.id],
               actor: test_actor()
             )

    loaded = Ash.load!(master, @totals, actor: test_actor())
    assert {loaded.total_cases, loaded.total_notices} == {2, 1}
    assert Decimal.equal?(loaded.total_fines, Decimal.new("2000.00"))
  end

  test "sorting by total fines puts the biggest first" do
    agency = agency()
    small = offender("Small Fines Ltd")
    big = offender("Big Fines Ltd")
    case_for(agency, small, "TOT-S-1")
    case_for(agency, big, "TOT-B-1")
    case_for(agency, big, "TOT-B-2")

    [first | _] =
      Offender
      |> Ash.Query.sort(total_fines: :desc)
      |> Ash.read!(actor: test_actor())

    assert first.id == big.id
  end
end
