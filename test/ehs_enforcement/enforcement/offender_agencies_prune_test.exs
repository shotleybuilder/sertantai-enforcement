defmodule EhsEnforcement.Enforcement.OffenderAgenciesPruneTest do
  @moduledoc """
  `OffenderAgencies.prune/1` removes each agency an offender has no live case
  or notice from, and archives the offenders with no live records at all
  (#34). Offender's `:remove_agency` re-checks for a live record in SQL, so a
  scrape adding one at the same time keeps its agency.

  Creating a record adds its agency already (#26), so each shape is built by
  creating the records, then setting `agencies` to the shape under test.
  """
  use EhsEnforcement.DataCase

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.{Offender, OffenderAgencies}

  setup do
    hse = agency!("Health and Safety Executive", :hse)
    ea = agency!("Environment Agency", :ea)
    onr = agency!("Office for Nuclear Regulation", :onr)

    # A case from HSE, but it lists ONR too: ONR goes
    stale = offender!("Stale Agency Ltd")
    case!(hse, stale, "PR-STALE-1")
    set_agencies!(stale, [hse.name, onr.name])

    # A case and a notice back both its agencies: kept
    backed = offender!("Backed Agencies Ltd")
    case!(hse, backed, "PR-BACKED-1")
    notice!(ea, backed, "PR-BACKED-N1")

    # Its ONR case is archived, its HSE case live: ONR goes
    half = offender!("Half Archived Ltd")
    case!(hse, half, "PR-HALF-1")
    :ok = Ash.destroy(case!(onr, half, "PR-HALF-2"), actor: test_actor())

    # No records, but lists an agency: archived
    listed = offender!("Listed No Records Ltd")
    set_agencies!(listed, [ea.name])

    # No records, no agencies: archived
    bare = offender!("Bare No Records Ltd")

    # Only an archived case: archived
    gone = offender!("Only Archived Case Ltd")
    :ok = Ash.destroy(case!(onr, gone, "PR-GONE-1"), actor: test_actor())

    %{
      hse: hse,
      ea: ea,
      onr: onr,
      stale: stale,
      backed: backed,
      half: half,
      listed: listed,
      bare: bare,
      gone: gone
    }
  end

  describe "Offender :remove_agency" do
    test "removes an agency the offender has no live record from", ctx do
      {:ok, updated} = remove(ctx.stale, ctx.onr.name)
      assert updated.agencies == [ctx.hse.name]
    end

    test "keeps an agency a live case backs, even when asked", ctx do
      {:ok, updated} = remove(ctx.stale, ctx.hse.name)
      assert Enum.sort(updated.agencies) == Enum.sort([ctx.hse.name, ctx.onr.name])
    end

    test "keeps an agency a live notice backs", ctx do
      {:ok, updated} = remove(ctx.backed, ctx.ea.name)
      assert Enum.sort(updated.agencies) == Enum.sort([ctx.hse.name, ctx.ea.name])
    end

    test "an archived case doesn't back its agency", ctx do
      {:ok, updated} = remove(ctx.half, ctx.onr.name)
      assert updated.agencies == [ctx.hse.name]
    end
  end

  describe "prune/1" do
    test "a dry run counts and writes nothing", ctx do
      assert {:ok, result} = OffenderAgencies.prune(actor: test_actor(), dry_run: true)

      assert result.offenders == 2
      assert result.pairs == 2
      assert result.no_records == 3
      assert result.updated == 0
      assert result.archived == 0
      assert result.errors == []

      assert agencies_of(ctx.stale) == Enum.sort([ctx.hse.name, ctx.onr.name])
      assert live?(ctx.listed)
    end

    test "a run removes stale agencies and archives offenders with no records", ctx do
      assert {:ok, result} = OffenderAgencies.prune(actor: test_actor())

      assert result.offenders == 2
      assert result.pairs == 2
      assert result.updated == 2
      assert result.no_records == 3
      assert result.archived == 3
      assert result.skipped == 0
      assert result.errors == []

      assert agencies_of(ctx.stale) == [ctx.hse.name]
      assert agencies_of(ctx.half) == [ctx.hse.name]
      assert agencies_of(ctx.backed) == Enum.sort([ctx.hse.name, ctx.ea.name])

      refute live?(ctx.listed)
      refute live?(ctx.bare)
      refute live?(ctx.gone)
      assert live?(ctx.stale)
    end

    test "a second run finds nothing to do" do
      assert {:ok, %{updated: 2, archived: 3}} = OffenderAgencies.prune(actor: test_actor())

      assert {:ok, %{offenders: 0, pairs: 0, no_records: 0, errors: []}} =
               OffenderAgencies.prune(actor: test_actor())
    end

    test "the mix task leaves the work to prune/1" do
      source = File.read!("lib/mix/tasks/prune_offender_agencies.ex")
      refute source =~ "Ash.load"
      refute source =~ "Ash.read"
      assert source =~ "OffenderAgencies.prune"
    end
  end

  defp remove(offender, name) do
    {:ok, offender} = Enforcement.get_offender(offender.id, actor: test_actor())
    Ash.update(offender, %{agency_name: name}, action: :remove_agency, actor: test_actor())
  end

  defp agency!(name, code) do
    {:ok, agency} =
      Enforcement.create_agency(%{name: name, code: code, enabled: true}, actor: test_actor())

    agency
  end

  defp offender!(name) do
    {:ok, offender} =
      Enforcement.create_offender(%{name: name, postcode: "PR1 1AA"}, actor: test_actor())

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
    Enum.sort(offender.agencies)
  end

  defp live?(offender) do
    require Ash.Query

    Offender
    |> Ash.Query.filter(id == ^offender.id)
    |> Ash.read_one!(actor: test_actor())
    |> is_struct()
  end
end
