defmodule EhsEnforcement.Enforcement.OffenderAgenciesBackfillTest do
  @moduledoc """
  `OffenderAgencies.backfill/1` adds each agency an offender has live cases or
  notices from to its `agencies`, and never removes one (session
  2026-11-30-offender-agencies-backfill, #30).

  Creating a record adds its agency already (#26), so each shape is built by
  creating the records, then setting `agencies` back to the gap under test.
  """
  use EhsEnforcement.DataCase

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.OffenderAgencies

  setup do
    hse = agency!("Health and Safety Executive", :hse)
    ea = agency!("Environment Agency", :ea)
    onr = agency!("Office for Nuclear Regulation", :onr)

    # A case, but empty agencies
    empty = offender!("Empty Agencies Ltd")
    case!(hse, empty, "BF-EMPTY-1")
    set_agencies!(empty, [])

    # A case and a notice from two agencies; the notice's is missing
    partial = offender!("Partial Agencies Ltd")
    case!(hse, partial, "BF-PARTIAL-1")
    notice!(ea, partial, "BF-PARTIAL-N1")
    set_agencies!(partial, [hse.name])

    # Already complete
    complete = offender!("Complete Agencies Ltd")
    case!(hse, complete, "BF-COMPLETE-1")

    # Lists an agency it has no records for: kept
    extra = offender!("Extra Agency Ltd")
    case!(hse, extra, "BF-EXTRA-1")
    set_agencies!(extra, [onr.name, hse.name])

    # Its only case is archived: nothing to add
    archived = offender!("Archived Case Ltd")
    archived_case = case!(onr, archived, "BF-ARCHIVED-1")
    :ok = Ash.destroy(archived_case, actor: test_actor())
    set_agencies!(archived, [])

    %{
      hse: hse,
      ea: ea,
      onr: onr,
      empty: empty,
      partial: partial,
      complete: complete,
      extra: extra,
      archived: archived
    }
  end

  test "a dry run counts the gaps and writes nothing", ctx do
    assert {:ok, result} = OffenderAgencies.backfill(actor: test_actor(), dry_run: true)

    assert result.offenders == 2
    assert result.pairs == 2
    assert result.updated == 0
    assert result.errors == []

    assert agencies_of(ctx.empty) == []
    assert agencies_of(ctx.partial) == [ctx.hse.name]
  end

  test "a run fills the gaps, keeps extra agencies, and skips archived records", ctx do
    assert {:ok, result} = OffenderAgencies.backfill(actor: test_actor())

    assert result.offenders == 2
    assert result.pairs == 2
    assert result.updated == 2
    assert result.errors == []

    assert agencies_of(ctx.empty) == [ctx.hse.name]
    assert agencies_of(ctx.partial) == Enum.sort([ctx.hse.name, ctx.ea.name])
    assert agencies_of(ctx.complete) == [ctx.hse.name]
    # untouched: nothing was missing
    assert agencies_of(ctx.extra) == [ctx.onr.name, ctx.hse.name]
    assert agencies_of(ctx.archived) == []
  end

  test "a second run finds nothing to do" do
    assert {:ok, %{updated: 2}} = OffenderAgencies.backfill(actor: test_actor())

    assert {:ok, %{offenders: 0, pairs: 0, updated: 0, errors: []}} =
             OffenderAgencies.backfill(actor: test_actor())
  end

  test "the mix task reads each resource once, not per offender" do
    source = File.read!("lib/mix/tasks/populate_offender_agencies.ex")
    refute source =~ "Ash.load", "the task loads records one by one"
    refute source =~ "Ash.read", "the task reads records itself"
    assert source =~ "OffenderAgencies.backfill"
  end

  defp agency!(name, code) do
    {:ok, agency} =
      Enforcement.create_agency(%{name: name, code: code, enabled: true}, actor: test_actor())

    agency
  end

  defp offender!(name) do
    {:ok, offender} =
      Enforcement.create_offender(%{name: name, postcode: "BF1 1AA"}, actor: test_actor())

    offender
  end

  defp set_agencies!(offender, agencies) do
    {:ok, offender} = Enforcement.get_offender(offender.id, actor: test_actor())
    {:ok, _} = Ash.update(offender, %{agencies: agencies}, action: :update, actor: test_actor())
  end

  defp case!(agency, offender, regulator_id) do
    {:ok, record} =
      Enforcement.create_case(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: regulator_id,
          offence_result: "Guilty - Fine",
          offence_fine: Decimal.new("1000"),
          offence_action_date: Date.utc_today()
        },
        actor: test_actor()
      )

    record
  end

  defp notice!(agency, offender, regulator_id) do
    {:ok, record} =
      Enforcement.create_notice(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: regulator_id,
          notice_date: Date.utc_today(),
          offence_action_type: "Improvement Notice"
        },
        actor: test_actor()
      )

    record
  end

  defp agencies_of(offender) do
    {:ok, offender} = Enforcement.get_offender(offender.id, actor: test_actor())
    offender.agencies
  end
end
