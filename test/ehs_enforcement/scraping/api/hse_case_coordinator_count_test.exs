defmodule EhsEnforcement.Scraping.Api.HseCaseCoordinatorCountTest do
  @moduledoc """
  #41: a known HSE case that's saved again comes back `{:ok, case}` marked
  `:updated` (not the duplicate error), and the live coordinator counts it as
  an update. Built from the anonymised fixtures; no test calls HSE.
  """
  use EhsEnforcement.DataCase

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.HseRawStore
  alias EhsEnforcement.Scraping.Api.HseCaseCoordinator
  alias EhsEnforcement.Scraping.Hse.{CaseProcessor, CaseScraper}

  # Companies House has no key in test, and the matcher logs new legislation
  @moduletag :capture_log

  setup do
    {:ok, _agency} =
      Enforcement.create_agency(
        %{name: "Health and Safety Executive", code: :hse, base_url: "https://hse.gov.uk"},
        actor: test_actor()
      )

    :ok
  end

  defp scraped_case(detail \\ HseRawStore.fixture("case_detail.json")) do
    basic = CaseScraper.basic_from_detail(detail)

    related =
      CaseScraper.related_from(HseRawStore.fixture("case_linked.json"), basic.regulator_id)

    details =
      CaseScraper.details_from(detail, HseRawStore.fixture("case_breaches.json"), related)

    Map.merge(basic, details)
  end

  test "a new case is marked :created; the same case again is updated and marked :updated" do
    assert {:ok, created} = CaseProcessor.process_and_create_case(scraped_case(), test_actor())
    assert created.__metadata__[:scrape_result] == :created

    changed = Map.put(HseRawStore.fixture("case_detail.json"), "totalFine", "30000.00")

    assert {:ok, updated} =
             CaseProcessor.process_and_create_case(scraped_case(changed), test_actor())

    assert updated.__metadata__[:scrape_result] == :updated
    assert updated.id == created.id
    assert Decimal.equal?(updated.offence_fine, Decimal.new("30000.00"))
  end

  test "the coordinator counts :created and :updated, and nothing for an error" do
    assert {1, 0} = HseCaseCoordinator.count_saved({:ok, scrape_result(:created)}, {0, 0})
    assert {0, 1} = HseCaseCoordinator.count_saved({:ok, scrape_result(:updated)}, {0, 0})
    assert {0, 0} = HseCaseCoordinator.count_saved({:error, :boom}, {0, 0})
  end

  defp scrape_result(result),
    do: Ash.Resource.put_metadata(%Enforcement.Case{}, :scrape_result, result)
end
