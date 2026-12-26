defmodule EhsEnforcement.Scraping.Mca.McaGoneYearTest do
  @moduledoc """
  A year whose GOV.UK page is gone (404) is a warning, not a session error, so
  a monthly run that finds only known cases doesn't fail and retry (#28).
  """
  use ExUnit.Case, async: true

  alias EhsEnforcement.Scraping.Agencies.Mca
  alias EhsEnforcement.Scraping.Mca.McaProsecutionScraper

  test "a gone year doesn't count as an error" do
    assert Mca.year_error_count([{2020, {:not_found, "https://www.gov.uk/x"}}]) == 0
  end

  test "a real year error still counts" do
    errors = [{2020, {:not_found, "https://www.gov.uk/x"}}, {2021, {:http_error, 500}}]
    assert Mca.year_error_count(errors) == 1
  end

  test "2020 points at its current report page (moved in 2020 from /prosecutions-2020)" do
    assert McaProsecutionScraper.html_year_url(2020) ==
             "https://www.gov.uk/government/publications/mca-enforcement-unit-prosecutions-2020/prosecutions-report-2020"
  end

  test "a year outside the HTML map has no URL" do
    assert McaProsecutionScraper.html_year_url(2019) == nil
  end
end
