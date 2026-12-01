defmodule EhsEnforcement.Scraping.Api.HseCoordinatorFilterTest do
  @moduledoc """
  The HSE coordinators' phase 2: which scraped records are new, changed or
  already known. Found by the first dev scrape on the new register APIs (#23):
  the scrapers give ISO date strings and the records hold Dates, so every known
  record was "updated" (cases then failed on the unique index), and an EA record
  with the same regulator_id hid a new HSE one.
  """
  use EhsEnforcement.DataCase, async: true

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Scraping.Api.{HseCaseCoordinator, HseNoticeCoordinator}
  alias EhsEnforcement.Scraping.Hse.CaseScraper.ScrapedCase

  setup do
    actor = test_actor()

    agency = fn code, name ->
      {:ok, a} =
        Enforcement.create_agency(%{name: name, code: code, base_url: "https://example.gov.uk"},
          actor: actor
        )

      a
    end

    {:ok, offender} = Enforcement.create_offender(%{name: "Example Ltd"}, actor: actor)

    %{
      actor: actor,
      hse: agency.(:hse, "Health and Safety Executive"),
      ea: agency.(:ea, "Environment Agency"),
      offender: offender
    }
  end

  defp scraped_case(id, date), do: %ScrapedCase{regulator_id: id, offence_action_date: date}

  describe "HseCaseCoordinator.filter_against_db/2" do
    setup %{actor: actor, hse: hse, ea: ea, offender: offender} do
      for {agency, id} <- [{hse, "4871708"}, {hse, "4858770"}, {ea, "4863593"}] do
        {:ok, _} =
          Enforcement.create_case(
            %{
              agency_id: agency.id,
              offender_id: offender.id,
              regulator_id: id,
              offence_action_date: ~D[2025-10-20],
              offence_action_type: "Court Case"
            },
            actor: actor
          )
      end

      :ok
    end

    test "a known case with the same date is existing, a changed date is updated", %{actor: actor} do
      {new, updated, existing} =
        HseCaseCoordinator.filter_against_db(
          [scraped_case("4871708", "2025-10-20"), scraped_case("4858770", "2025-09-26")],
          actor
        )

      assert new == []
      assert Enum.map(updated, & &1.regulator_id) == ["4858770"]
      assert Enum.map(existing, & &1.regulator_id) == ["4871708"]
    end

    test "an EA case with the same regulator_id doesn't hide a new HSE case", %{actor: actor} do
      {new, [], []} =
        HseCaseCoordinator.filter_against_db([scraped_case("4863593", "2025-10-20")], actor)

      assert Enum.map(new, & &1.regulator_id) == ["4863593"]
    end
  end

  describe "HseNoticeCoordinator.filter_against_db/2" do
    setup %{actor: actor, hse: hse, ea: ea, offender: offender} do
      for {agency, id} <- [{hse, "316288634"}, {ea, "316293996"}] do
        {:ok, _} =
          Enforcement.create_notice(
            %{
              agency_id: agency.id,
              offender_id: offender.id,
              regulator_id: id,
              offence_action_date: ~D[2026-10-23]
            },
            actor: actor
          )
      end

      :ok
    end

    test "a known notice with the same date is existing; an EA one doesn't count", %{
      actor: actor
    } do
      {new, updated, existing} =
        HseNoticeCoordinator.filter_against_db(
          [
            %{regulator_id: "316288634", offence_action_date: "2026-10-23"},
            %{regulator_id: "316293996", offence_action_date: "2026-10-23"}
          ],
          actor
        )

      assert Enum.map(new, & &1.regulator_id) == ["316293996"]
      assert updated == []
      assert Enum.map(existing, & &1.regulator_id) == ["316288634"]
    end
  end
end
