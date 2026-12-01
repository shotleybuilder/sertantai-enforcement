defmodule EhsEnforcement.Scraping.Hse.CaseScraperTest do
  use EhsEnforcement.DataCase

  alias EhsEnforcement.Configuration.ScrapingConfig
  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Scraping.Hse.Api
  alias EhsEnforcement.Scraping.Hse.CaseScraper
  alias EhsEnforcement.Scraping.Hse.CaseScraper.ScrapedCase

  # The error paths log by design
  @moduletag :capture_log

  # Recorded from HSE's convictions API (2026-12-01), names and addresses
  # replaced. No test calls HSE: Req.Test serves these (#23).
  @fixtures Path.expand("../../../fixtures/hse/api", __DIR__)

  @opts [
    config: %ScrapingConfig{
      id: "test",
      requests_per_minute: 600,
      pause_between_pages_ms: 0,
      network_timeout_ms: 5_000
    },
    retry_delay_ms: 0
  ]

  defp fixture(name), do: @fixtures |> Path.join(name) |> File.read!() |> Jason.decode!()

  # Serves the fixtures by API path; `overrides` maps a path prefix to a body or status.
  defp stub_api(overrides \\ %{}) do
    Req.Test.stub(Api, fn conn ->
      send(self(), {:hse_request, conn.request_path, conn.query_string})

      override =
        Enum.find_value(overrides, fn {prefix, v} ->
          if String.starts_with?(conn.request_path, prefix), do: v
        end)

      case override || route(conn.request_path) do
        status when is_integer(status) -> Plug.Conn.send_resp(conn, status, "")
        body -> Req.Test.json(conn, body)
      end
    end)
  end

  defp route("/api/GetCaseSearchResults"), do: fixture("case_search_page.json")
  defp route("/api/GetCaseById/" <> _), do: fixture("case_detail.json")
  defp route("/api/GetBreachesByCaseId/" <> _), do: fixture("case_breaches.json")
  defp route("/api/GetLinkedCasesByCaseId/" <> _), do: fixture("case_linked.json")

  describe "case_exists?/1" do
    test "returns false when case does not exist" do
      assert {:ok, false} = CaseScraper.case_exists?("NONEXISTENT123", test_actor())
    end

    test "returns true when case exists" do
      # Create a test case using Ash
      agency = create_test_agency()
      offender = create_test_offender()

      {:ok, _case_record} =
        Enforcement.create_case(
          %{
            agency_id: agency.id,
            offender_id: offender.id,
            regulator_id: "TEST123",
            offence_action_date: ~D[2023-01-15],
            offence_action_type: "Court Case"
          },
          actor: test_actor()
        )

      assert {:ok, true} = CaseScraper.case_exists?("TEST123", test_actor())
    end
  end

  describe "cases_exist?/1" do
    test "returns correct existence map for multiple regulator IDs" do
      # Create one existing case
      agency = create_test_agency()
      offender = create_test_offender()

      {:ok, _case} =
        Enforcement.create_case(
          %{
            agency_id: agency.id,
            offender_id: offender.id,
            regulator_id: "EXISTS123",
            offence_action_date: ~D[2023-01-15],
            offence_action_type: "Court Case"
          },
          actor: test_actor()
        )

      regulator_ids = ["EXISTS123", "NOTEXISTS456", "ALSONOTEXISTS789"]

      assert {:ok, results} = CaseScraper.cases_exist?(regulator_ids, test_actor())
      assert results["EXISTS123"] == true
      assert results["NOTEXISTS456"] == false
      assert results["ALSONOTEXISTS789"] == false
    end
  end

  describe "ScrapedCase struct" do
    test "can encode to JSON" do
      scraped_case = %ScrapedCase{
        regulator_id: "TEST123",
        offender_name: "Test Company Ltd",
        offence_action_date: ~D[2023-01-15],
        page_number: 1,
        scrape_timestamp: DateTime.utc_now()
      }

      assert Jason.encode!(scraped_case)
    end
  end

  describe "scrape_page_basic/2 (GetCaseSearchResults)" do
    test "maps a page of search results to ScrapedCase structs, in the API's order" do
      stub_api()

      assert {:ok, cases} = CaseScraper.scrape_page_basic(3, @opts)
      assert length(cases) == 10

      [first | _] = cases
      assert %ScrapedCase{} = first
      assert first.regulator_id == "4871708"
      assert first.offender_name == "Example Defendant 1 Ltd"
      assert first.offence_action_date == "2025-10-20"
      assert first.offender_local_authority == "Warrington UA"
      assert first.offender_main_activity == "02400 - SUPPORT SERVICES TO FORESTRY"
      assert first.page_number == 3
      assert %DateTime{} = first.scrape_timestamp

      assert Enum.map(cases, & &1.regulator_id) ==
               Enum.map(fixture("case_search_page.json")["caseData"], & &1["caseNo"])
    end

    test "asks for the current register for convictions and the 1-10 year one for history" do
      stub_api()

      {:ok, _} = CaseScraper.scrape_page_basic(1, @opts)
      assert_received {:hse_request, "/api/GetCaseSearchResults", query}
      assert URI.decode_query(query)["timeframe"] == "current"
      assert URI.decode_query(query)["page"] == "1"

      {:ok, _} = CaseScraper.scrape_page_basic(2, Keyword.put(@opts, :database, "history"))
      assert_received {:hse_request, "/api/GetCaseSearchResults", query}
      assert URI.decode_query(query)["timeframe"] == "history"
    end

    test "refuses a database the new register doesn't have, without a request" do
      stub_api()

      assert {:error, {:unsupported_database, "appeals"}} =
               CaseScraper.scrape_page_basic(1, Keyword.put(@opts, :database, "appeals"))

      refute_received {:hse_request, _, _}
    end

    test "returns the error when HSE refuses the request" do
      stub_api(%{"/api/GetCaseSearchResults" => 403})

      assert {:error, {:http_error, 403}} = CaseScraper.scrape_page_basic(1, @opts)
    end

    test "an empty page is an empty list" do
      stub_api(%{"/api/GetCaseSearchResults" => %{"totalRows" => 0, "caseData" => []}})

      assert {:ok, []} = CaseScraper.scrape_page_basic(99, @opts)
    end
  end

  describe "scrape_case_details/3 (GetCaseById, GetBreachesByCaseId, GetLinkedCasesByCaseId)" do
    test "maps a case with several breaches, Acts and Regulations" do
      stub_api()

      assert {:ok, details} = CaseScraper.scrape_case_details("4900001", "convictions", @opts)

      assert details.offender_industry == "Construction"
      assert details.offender_local_authority == "Bradford"
      assert details.offender_main_activity == "43991 - SCAFFOLD ERECTION"
      assert Decimal.equal?(details.offence_fine, Decimal.new("27300.00"))
      assert Decimal.equal?(details.offence_costs, Decimal.new("1250.50"))

      # Sorted by breach ID; the Act when given, else the Regulations
      assert details.offence_number == 3

      assert details.offence_breaches ==
               "Health and Safety At Work Act 1974, Section 33; " <>
                 "Health and Safety At Work Act 1974, Section 33; " <>
                 "Construction (Design and Management) Regulations 2015 (No 15) para 2"

      # The last breach's hearing
      assert details.offence_result == "Fine"
      assert details.offence_hearing_date == "2026-06-04"

      assert details.related_cases == "HSE_4900002"
    end

    test "leaves out fields the API sends empty, and a case with no breaches has none" do
      detail = Map.merge(fixture("case_detail.json"), %{"industry" => "", "totalFine" => nil})

      stub_api(%{
        "/api/GetCaseById/" => detail,
        "/api/GetBreachesByCaseId/" => [],
        "/api/GetLinkedCasesByCaseId/" => []
      })

      assert {:ok, details} = CaseScraper.scrape_case_details("4900001", "convictions", @opts)

      refute Map.has_key?(details, :offender_industry)
      refute Map.has_key?(details, :offence_fine)
      refute Map.has_key?(details, :offence_breaches)
      refute Map.has_key?(details, :offence_result)
      refute Map.has_key?(details, :related_cases)
      assert details.offence_number == 0
    end

    test "a failed detail request is an error" do
      stub_api(%{"/api/GetCaseById/" => 500})

      assert {:error, {:http_error, 500}} =
               CaseScraper.scrape_case_details("4900001", "convictions", @opts)
    end
  end

  describe "scrape_page/2 and scrape_case_by_id/2" do
    test "scrape_page enriches each case with its details" do
      stub_api()

      assert {:ok, [first | _] = cases} = CaseScraper.scrape_page(1, @opts)
      assert length(cases) == 10
      assert first.regulator_id == "4871708"
      assert first.offence_number == 3
      assert first.offender_industry == "Construction"
    end

    test "scrape_page keeps a case's basic fields when its details fail" do
      stub_api(%{"/api/GetCaseById/" => 500})

      assert {:ok, [first | _]} = CaseScraper.scrape_page(1, @opts)
      assert first.regulator_id == "4871708"
      assert first.offence_number == nil
    end

    test "scrape_case_by_id builds the case from its detail" do
      stub_api()

      assert {:ok, %ScrapedCase{} = c} = CaseScraper.scrape_case_by_id("4900001", @opts)
      assert c.regulator_id == "4900001"
      assert c.offender_name == "Example Builders Ltd"
      assert c.offence_action_date == "2025-01-14"
      assert c.offence_number == 3
    end

    test "scrape_case_by_id: an unknown case is :case_not_found" do
      stub_api(%{"/api/GetCaseById/" => 404})

      assert {:error, :case_not_found} = CaseScraper.scrape_case_by_id("1", @opts)
    end
  end

  describe "Api.case_url/1" do
    test "is the case's public page on the new register" do
      assert Api.case_url("4900001") == "https://convictions.hse.gov.uk/details/4900001"
    end
  end

  defp create_test_agency do
    {:ok, agency} =
      Enforcement.create_agency(
        %{
          name: "Health and Safety Executive",
          code: :hse,
          base_url: "https://hse.gov.uk"
        },
        actor: test_actor()
      )

    agency
  end

  defp create_test_offender do
    {:ok, offender} =
      Enforcement.create_offender(
        %{
          name: "Test Company Limited"
        },
        actor: test_actor()
      )

    offender
  end
end
