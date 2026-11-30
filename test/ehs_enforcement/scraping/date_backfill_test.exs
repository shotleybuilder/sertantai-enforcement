defmodule EhsEnforcement.Scraping.DateBackfillTest do
  @moduledoc "mix ehs.backfill_dates (admin-production-split.md §4.4, step 6c)."
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.{Case, Notice}
  alias EhsEnforcement.Scraping.DateBackfill
  alias EhsEnforcement.Scraping.Opss.OpssEnforcementScraper.ScrapedAction

  @opss_url "https://www.gov.uk/government/publications/opss-enforcement-actions/opss-enforcement-actions-january-2024"
  @nrw_url "https://naturalresources.wales/about-us/news-and-blogs/news/crosskeys-man-fined/?lang=en"
  @nrw_undated_url "https://naturalresources.wales/about-us/news-and-blogs/news/nrw-cracks-down/?lang=en"

  defp undated_case!(agency, offender, attrs) do
    {:ok, c} =
      Enforcement.create_case(
        Map.merge(%{agency_id: agency.id, offender_id: offender.id}, attrs),
        actor: test_actor()
      )

    c
  end

  defp undated_notice!(agency, offender, attrs) do
    {:ok, n} =
      Enforcement.create_notice(
        Map.merge(%{agency_id: agency.id, offender_id: offender.id}, attrs),
        actor: test_actor()
      )

    n
  end

  # Fake sources, in the shapes the scrapers return.
  defp fetchers(calls) do
    %{
      opss_period: fn period ->
        send(calls, {:fetch, :opss, period})

        {:ok,
         [
           %ScrapedAction{
             business_name: "GOOD LIFES STORE (online seller, based in China)",
             action_type: "Recall Notice",
             action_date: ~D[2024-01-15],
             period: period
           }
         ]}
      end,
      caa_text: fn fy ->
        send(calls, {:fetch, :caa, fy})
        {:ok, File.read!("test/fixtures/caa/prosecutions_2019_2020.txt")}
      end,
      nrw_article: fn
        @nrw_undated_url = url ->
          send(calls, {:fetch, :nrw, url})

          {:ok,
           %{publication_date: ~D[2024-10-25], content: "NRW has issued Remediation Notices."}}

        url ->
          send(calls, {:fetch, :nrw, url})

          {:ok,
           %{
             publication_date: ~D[2024-10-02],
             content:
               "Stephen Chard was caught fishing on 5 June earlier this year during a patrol. " <>
                 "On the 3 September, Mr Chard was found guilty via the Single Justice Procedure."
           }}
      end
    }
  end

  setup do
    offender = offender()

    agencies =
      Map.new([:caa, :nrw, :mca, :orr, :opss, :hse], fn code -> {code, agency(code)} end)

    rows = %{
      hearing:
        undated_case!(agencies.orr, offender, %{
          regulator_id: "orr_2021_qts_20210510",
          offence_hearing_date: ~D[2021-05-10]
        }),
      caa:
        undated_case!(agencies.caa, offender, %{
          regulator_id: "caa_ai_20192020_jonathan_clark_00000000"
        }),
      nrw:
        undated_case!(agencies.nrw, offender, %{
          regulator_id: "nrw_00000000_c7b799da",
          url: @nrw_url
        }),
      nrw_twin:
        undated_case!(agencies.nrw, offender, %{
          regulator_id: "nrw_00000000_aaaa1111",
          url: @nrw_url
        }),
      nrw_published:
        undated_case!(agencies.nrw, offender, %{
          regulator_id: "nrw_00000000_bbbb2222",
          url: @nrw_undated_url,
          offence_result: "Fined £1,500 and ordered to pay part of NRW’s investigation costs"
        }),
      nrw_not_court:
        undated_case!(agencies.nrw, offender, %{
          regulator_id: "nrw_00000000_cccc3333",
          url: @nrw_undated_url,
          offence_result:
            "Remediation Notice issued, and the offender complied with all requirements"
        }),
      mca:
        undated_case!(agencies.mca, offender, %{
          regulator_id: "mca_2021_craig_petre_00000000",
          offence_result: "Craig Petre was today (June 1) sentenced at Hove Crown Court."
        }),
      orr_file:
        undated_case!(agencies.orr, offender, %{
          regulator_id: "orr_2015_xervon_00000000",
          url:
            "https://www.orr.gov.uk/sites/default/files/om/2015-12-21-xervon-palmers-prosecution.pdf"
        }),
      orr_gap:
        undated_case!(agencies.orr, offender, %{
          regulator_id: "orr_2013_berkhampstead_00000000",
          url:
            "https://www.orr.gov.uk/sites/default/files/om/berkhampstead-station-prosecution.pdf"
        }),
      opss:
        undated_notice!(agencies.opss, offender, %{
          regulator_id: "opss_recall_notice_20240000_good_lifes_store_online_seller_based_in",
          url: @opss_url
        }),
      opss_gap:
        undated_notice!(agencies.opss, offender, %{
          regulator_id: "opss_recall_notice_20240000_someone_else",
          url: @opss_url
        }),
      dated: case_for(agencies.hse, offender, "HSE-1")
    }

    %{rows: rows}
  end

  defp by_id(results), do: Map.new(results, &{&1.record.id, &1})

  test "plan/2 dates each row by its source, and lists the rest as gaps", %{rows: rows} do
    {fixes, gaps} = DateBackfill.plan(test_actor(), fetchers: fetchers(self()))
    fixes = by_id(fixes)
    gaps = by_id(gaps)

    assert fixes[rows.hearing.id].changes == %{offence_action_date: ~D[2021-05-10]}
    assert fixes[rows.hearing.id].source == "hearing"

    both = &%{offence_hearing_date: &1, offence_action_date: &1}
    assert fixes[rows.caa.id].changes == both.(~D[2019-09-26])
    assert fixes[rows.nrw.id].changes == both.(~D[2024-09-03])
    assert fixes[rows.nrw_twin.id].changes == both.(~D[2024-09-03])
    assert fixes[rows.mca.id].changes == both.(~D[2021-06-01])

    # No court date in the article: a prosecution takes the publication date;
    # a row with no court outcome isn't dated.
    assert fixes[rows.nrw_published.id].changes == both.(~D[2024-10-25])
    assert fixes[rows.nrw_published.id].source == "nrw-article-published"
    assert gaps[rows.nrw_not_court.id].reason =~ "not a prosecution"
    assert fixes[rows.orr_file.id].changes == both.(~D[2015-12-21])

    assert fixes[rows.opss.id].changes == %{
             notice_date: ~D[2024-01-15],
             offence_action_date: ~D[2024-01-15]
           }

    assert gaps[rows.orr_gap.id].reason =~ "ORR"
    assert gaps[rows.opss_gap.id].reason =~ "OPSS"
    refute fixes[rows.dated.id] || gaps[rows.dated.id]
    assert map_size(fixes) == 8 and map_size(gaps) == 3

    # One fetch per source: NRW rows that share an article share the fetch.
    assert_received {:fetch, :nrw, @nrw_url}
    assert_received {:fetch, :nrw, @nrw_undated_url}
    refute_received {:fetch, :nrw, _}
    assert_received {:fetch, :caa, "2019-2020"}
    assert_received {:fetch, :opss, "opss-enforcement-actions-january-2024"}
  end

  test "a date outside 1990..today is a gap", %{rows: rows} do
    {_fixes, gaps} =
      DateBackfill.plan(test_actor(), fetchers: fetchers(self()), today: ~D[2024-01-01])

    assert by_id(gaps)[rows.nrw.id].reason =~ "outside"
  end

  test "apply_fixes/2 sets only the dates, keeps every id and regulator_id, and logs a Case event",
       %{rows: rows} do
    counts = fn ->
      {Ash.count!(Case, actor: test_actor()), Ash.count!(Notice, actor: test_actor())}
    end

    before = counts.()

    {fixes, _gaps} = DateBackfill.plan(test_actor(), fetchers: fetchers(self()))
    assert {8, []} = DateBackfill.apply_fixes(fixes, test_actor())

    assert counts.() == before

    caa = Ash.get!(Case, rows.caa.id, actor: test_actor())
    assert caa.offence_action_date == ~D[2019-09-26]
    assert caa.offence_hearing_date == ~D[2019-09-26]
    assert caa.regulator_id == rows.caa.regulator_id

    opss = Ash.get!(Notice, rows.opss.id, actor: test_actor())
    assert opss.notice_date == ~D[2024-01-15]
    assert opss.regulator_id == rows.opss.regulator_id

    # The Event resource has no read action: count the log rows directly.
    %{rows: [[events]]} =
      Repo.query!(
        "SELECT count(*) FROM events WHERE record_id = $1 AND action = 'correct_dates'",
        [Ecto.UUID.dump!(rows.caa.id)]
      )

    assert events == 1

    # A second run finds only the gaps.
    {[], gaps} = DateBackfill.plan(test_actor(), fetchers: fetchers(self()))
    assert length(gaps) == 3
  end

  test "archive_cases/2 archives the reviewed rows, and the next plan doesn't see them",
       %{rows: rows} do
    assert {1, []} = DateBackfill.archive_cases([rows.nrw_not_court.id], test_actor())
    refute Ash.get!(Case, rows.nrw_not_court.id, actor: test_actor(), error?: false)

    {_fixes, gaps} = DateBackfill.plan(test_actor(), fetchers: fetchers(self()))
    refute Enum.any?(gaps, &(&1.record.id == rows.nrw_not_court.id))
  end

  test "report_csv/2 has a line per changed field and per gap", %{rows: rows} do
    {fixes, gaps} = DateBackfill.plan(test_actor(), fetchers: fetchers(self()))
    csv = DateBackfill.report_csv(fixes, gaps)
    lines = String.split(csv, "\n", trim: true)

    assert hd(lines) == "id,table,agency,regulator_id,field,old,new,source"
    # 1 (hearing) + 6 × 2 (both dates) + 1 × 2 (OPSS) + 3 gaps
    assert length(lines) == 1 + 1 + 12 + 2 + 3

    assert csv =~
             "#{rows.caa.id},cases,caa,#{rows.caa.regulator_id},offence_action_date,,2019-09-26,caa-pdf-date-column"

    assert csv =~ "#{rows.orr_gap.id},cases,orr,"
  end
end
