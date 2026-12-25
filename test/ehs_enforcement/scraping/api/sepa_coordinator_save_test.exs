defmodule EhsEnforcement.Scraping.Api.SepaCoordinatorSaveTest do
  @moduledoc """
  #31: SEPA records that a re-scrape finds changed are saved and counted, and
  records of different types for the same person and date are both stored.
  Drives `SepaCoordinator.save_records/3` with scraped structs; no SEPA calls.
  """
  use EhsEnforcement.DataCase

  require Ash.Query

  alias EhsEnforcement.Enforcement.{Agency, Notice}
  alias EhsEnforcement.Scraping.Api.SepaCoordinator
  alias EhsEnforcement.Scraping.Sepa.SepaPenaltyProcessor
  alias EhsEnforcement.Scraping.Sepa.SepaPenaltyScraper.ScrapedPenalty

  @name "Example Farm Ltd, Perth, PH1"

  setup do
    {:ok, agency} =
      Ash.create(
        Agency,
        %{
          name: "Scottish Environment Protection Agency",
          code: :sepa,
          base_url: "https://beta.sepa.scot"
        },
        actor: test_actor()
      )

    %{agency: agency}
  end

  describe "colliding records of different types" do
    test "an FMP and a costs recovery for one name and date get different IDs" do
      {:ok, fmp} = SepaPenaltyProcessor.process_penalty(fmp())
      {:ok, cr} = SepaPenaltyProcessor.process_penalty(costs_recovery())

      assert fmp.regulator_id != cr.regulator_id
      assert String.starts_with?(cr.regulator_id, "sepa_cr_")
    end

    test "both are stored" do
      assert {2, 0, 0} =
               SepaCoordinator.save_records("test", [fmp(), costs_recovery()], test_actor())

      assert length(sepa_notices()) == 2
    end
  end

  describe "a changed record already stored" do
    test "an FMP with a new amount is updated and counted" do
      assert {1, 0, 0} = SepaCoordinator.save_records("test", [fmp()], test_actor())

      changed = fmp(penalty_amount: Decimal.new("1000"))
      assert {0, 1, 0} = SepaCoordinator.save_records("test", [changed], test_actor())

      assert [notice] = sepa_notices()
      assert Decimal.equal?(notice.penalty_amount, Decimal.new("1000"))
    end

    test "a costs recovery stored under its old-form ID is updated in place", %{agency: agency} do
      {:ok, processed} = SepaPenaltyProcessor.process_penalty(costs_recovery())
      legacy_id = processed.legacy_regulator_id
      refute legacy_id == processed.regulator_id

      # As stored before #31: the old ID form.
      {:ok, _} =
        SepaPenaltyProcessor.create_notice_from_processed(
          %{processed | regulator_id: legacy_id},
          test_actor()
        )

      assert [%{agency_id: agency_id}] = sepa_notices()
      assert agency_id == agency.id

      changed = costs_recovery(penalty_amount: Decimal.new("400.00"))
      assert {0, 1, 0} = SepaCoordinator.save_records("test", [changed], test_actor())

      assert [notice] = sepa_notices()
      assert notice.regulator_id == legacy_id
      assert Decimal.equal?(notice.penalty_amount, Decimal.new("400"))
    end

    test "an FMP's old ID never matches a costs recovery" do
      assert {1, 0, 0} = SepaCoordinator.save_records("test", [fmp()], test_actor())
      assert {1, 0, 0} = SepaCoordinator.save_records("test", [costs_recovery()], test_actor())
      assert length(sepa_notices()) == 2
    end
  end

  describe "an unchanged record" do
    test "is existing, not updated, whatever the amount's scale" do
      assert {1, 0, 0} = SepaCoordinator.save_records("test", [fmp()], test_actor())

      same = fmp(penalty_amount: Decimal.new("600.00"))
      assert {0, 0, 1} = SepaCoordinator.save_records("test", [same], test_actor())
    end
  end

  defp sepa_notices do
    Notice
    |> Ash.Query.filter(agency.code == :sepa)
    |> Ash.read!(actor: test_actor())
  end

  defp fmp(overrides \\ []) do
    scraped(
      %{
        penalty_type: "Fixed monetary penalty",
        penalty_amount: Decimal.new("600"),
        section_type: :penalties
      },
      overrides
    )
  end

  defp costs_recovery(overrides \\ []) do
    scraped(
      %{
        penalty_type: "Costs recovery",
        penalty_amount: Decimal.new("250.00"),
        section_type: :costs_recovery
      },
      overrides
    )
  end

  defp scraped(type_fields, overrides) do
    %{
      name_and_address: @name,
      date: "12/03/2025",
      offence_details: "Environmental Protection Act 1990. Section 33 - Test offence.",
      documentation_url: nil,
      legislation_breached: nil,
      year: 2025,
      scrape_timestamp: DateTime.utc_now()
    }
    |> Map.merge(type_fields)
    |> Map.merge(Map.new(overrides))
    |> then(&struct(ScrapedPenalty, &1))
  end
end
