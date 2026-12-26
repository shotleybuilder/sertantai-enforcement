defmodule EhsEnforcement.Scraping.Fra.FraSinceDateTest do
  @moduledoc """
  The weekly FRA job's `since_date` reaches the scraper, and notices issued
  before it are dropped on our side as well (#32).
  """
  use ExUnit.Case, async: true

  alias EhsEnforcement.Scraping.Agencies.Fra
  alias EhsEnforcement.Scraping.Fra.FraNoticeScraper
  alias EhsEnforcement.Scraping.Fra.FraNoticeScraper.ScrapedNotice

  test "validate_params/1 keeps since_date" do
    assert {:ok, params} = Fra.validate_params(since_date: ~D[2026-11-26])
    assert params.since_date == ~D[2026-11-26]
  end

  test "validate_params/1 leaves since_date nil when none is given" do
    assert {:ok, params} = Fra.validate_params([])
    assert params.since_date == nil
  end

  describe "issued_since/2" do
    setup do
      notices =
        "test/fixtures/fra/wpdatatables_page1.json"
        |> File.read!()
        |> Jason.decode!()
        |> Map.fetch!("data")
        |> Enum.map(fn [uprn, frs, issue_date | _] ->
          %ScrapedNotice{uprn: uprn, frs: frs, issue_date: issue_date}
        end)

      %{notices: notices}
    end

    test "drops notices issued before the date", %{notices: notices} do
      kept = FraNoticeScraper.issued_since(notices, ~D[2025-10-28])

      assert Enum.map(kept, & &1.issue_date) == ["06/11/2025", "01/11/2025", "28/10/2025"]
    end

    test "keeps everything with no date", %{notices: notices} do
      assert FraNoticeScraper.issued_since(notices, nil) == notices
    end

    test "keeps a notice whose date doesn't parse, for the processor to reject" do
      odd = %ScrapedNotice{issue_date: "not a date"}
      assert FraNoticeScraper.issued_since([odd], ~D[2025-01-01]) == [odd]
    end
  end
end
