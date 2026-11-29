defmodule EhsEnforcement.Enforcement.ArchivalIdentityTest do
  @moduledoc """
  Decision 2 (session 2026-11-29-admin-split-archival): a re-scraped archived
  case stays archived, while archived offenders and legislation leave their
  unique identities so find-or-create makes a fresh row.
  """
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.{Case, Offender}
  alias EhsEnforcement.Legislation.TieredMatcher

  test "a re-scrape of an archived case stays archived" do
    agency = agency()
    offender = offender()
    case_record = case_for(agency, offender, "RESCRAPE-1")
    archive!(case_record)

    assert {:error, _} =
             Enforcement.create_case(
               %{
                 agency_id: agency.id,
                 offender_id: offender.id,
                 regulator_id: "RESCRAPE-1",
                 offence_action_date: Date.utc_today()
               },
               actor: test_actor()
             )

    assert read_archived(Case, case_record.id).archived_at
    assert {:error, _} = Ash.get(Case, case_record.id, actor: test_actor())
  end

  test "find-or-create makes a fresh offender after the old one is archived" do
    old = offender("Find Or Create Ltd")
    archive!(old)

    assert {:ok, fresh} =
             Offender.find_or_create_offender(
               %{name: "Find Or Create Ltd", postcode: nil},
               test_actor()
             )

    assert fresh.id != old.id
    assert is_nil(fresh.archived_at)
  end

  test "find-or-create makes fresh legislation after the old one is archived" do
    {:ok, old} =
      TieredMatcher.find_or_create(%{title: "Archived Matcher Act", year: 2003},
        actor: test_actor()
      )

    archive!(old)

    assert {:ok, fresh} =
             TieredMatcher.find_or_create(%{title: "Archived Matcher Act", year: 2003},
               actor: test_actor()
             )

    assert fresh.id != old.id
  end
end
