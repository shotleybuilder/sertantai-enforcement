defmodule EhsEnforcement.Scraping.Hse.NoticeScraperTest do
  # Req.Test stubs are per process, so the tests can run concurrently
  use ExUnit.Case, async: true

  alias EhsEnforcement.Configuration.ScrapingConfig
  alias EhsEnforcement.Scraping.Hse.Api
  alias EhsEnforcement.Scraping.Hse.NoticeScraper

  # The error paths log by design
  @moduletag :capture_log

  # Recorded from HSE's notices API (2026-12-01), names and addresses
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

  defp route("/api/GetNotices"), do: fixture("notice_search_page.json")
  defp route("/api/GetNoticeById/" <> _), do: fixture("notice_detail.json")
  defp route("/api/GetBreachesByNoticeNo/" <> _), do: fixture("notice_breaches.json")

  describe "get_hse_notices/2 (GetNotices)" do
    test "maps a page of notices, in the API's order" do
      stub_api()

      notices = NoticeScraper.get_hse_notices([page_number: 1, country: "England"], @opts)

      assert length(notices) == 10
      [first | _] = notices

      assert first == %{
               regulator_id: "316288634",
               offender_name: "Example Recipient 1 Ltd",
               offence_action_type: "Improvement Notice",
               offence_action_date: "2026-10-23",
               offender_local_authority: "Exeter",
               offender_sic: "22220 - MF OF PLASTIC PACKING GOODS",
               offender_country: "England"
             }

      assert Enum.map(notices, & &1.regulator_id) ==
               Enum.map(fixture("notice_search_page.json")["noticeData"], & &1["noticeNo"])
    end

    test "sends the country filter, and leaves it empty for All" do
      stub_api()

      NoticeScraper.get_hse_notices([page_number: 2, country: "Scotland"], @opts)
      assert_received {:hse_request, "/api/GetNotices", query}
      params = URI.decode_query(query)
      assert params["country"] == "Scotland"
      assert params["noticetype"] == "all"
      assert params["page"] == "2"

      NoticeScraper.get_hse_notices([page_number: 1, country: "All"], @opts)
      assert_received {:hse_request, "/api/GetNotices", query}
      assert URI.decode_query(query)["country"] == ""
    end

    test "returns the error when HSE refuses the request" do
      stub_api(%{"/api/GetNotices" => 403})

      assert {:error, {:http_error, 403}} =
               NoticeScraper.get_hse_notices([page_number: 1, country: "All"], @opts)
    end

    test "an empty page is an empty list" do
      stub_api(%{"/api/GetNotices" => %{"totalRows" => 0, "noticeData" => []}})

      assert [] = NoticeScraper.get_hse_notices([page_number: 9_999, country: "All"], @opts)
    end
  end

  describe "get_notice_details/2 (GetNoticeById)" do
    test "maps the details, leaving out empty fields" do
      stub_api()

      details = NoticeScraper.get_notice_details("316288634", @opts)

      assert details.offence_description =~ "IN-316288634 served"
      assert details.offender_main_activity == "22220 - MF OF PLASTIC PACKING GOODS"
      assert details.offender_industry == "Manufacturing"
      assert details.offence_result == "As Served"
      assert details.offence_compliance_date == "2026-12-18"
      # revComplianceDate is "" in the fixture
      refute Map.has_key?(details, :offence_revised_compliance_date)
    end

    test "accepts a notice map, and is %{} on error" do
      stub_api()

      assert %{offence_result: "As Served"} =
               NoticeScraper.get_notice_details(%{notice_number: "316288634"}, @opts)

      stub_api(%{"/api/GetNoticeById/" => 500})
      assert NoticeScraper.get_notice_details("316288634", @opts) == %{}
    end
  end

  describe "get_notice_breaches/2 (GetBreachesByNoticeNo)" do
    test "lists a notice's several breaches in breach order" do
      stub_api(%{"/api/GetBreachesByNoticeNo/" => Enum.reverse(fixture("notice_breaches.json"))})

      assert NoticeScraper.get_notice_breaches("316288634", @opts) == %{
               offence_breaches: [
                 "Health and Safety At Work Act 1974, Section 2, Sub Section 1",
                 "Health and Safety At Work Act 1974, Section 3, Sub Section 1",
                 "Control of Asbestos Regulations 2012 (No 4) para 8"
               ]
             }
    end

    test "is an empty list on error" do
      stub_api(%{"/api/GetBreachesByNoticeNo/" => 404})

      assert NoticeScraper.get_notice_breaches("316288634", @opts) == %{offence_breaches: []}
    end
  end

  describe "Api.notice_url/1" do
    test "is the notice's public page on the new register" do
      assert Api.notice_url("316288634") == "https://notices.hse.gov.uk/details/316288634"
    end
  end
end
