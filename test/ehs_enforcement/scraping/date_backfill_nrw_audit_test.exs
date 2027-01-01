defmodule EhsEnforcement.Scraping.DateBackfillNrwAuditTest do
  @moduledoc "DateBackfill.audit_nrw_hearing/3 (2026-11-30-enforcement-date-provenance)."
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Case
  alias EhsEnforcement.Scraping.DateBackfill
  alias EhsEnforcement.Scraping.DateBackfill.Check

  require Ash.Query

  @base "https://naturalresources.wales/about-us/news-and-blogs/news/"

  # Fake articles, in the shape NrwNewsScraper returns, published 2 October 2024.
  @articles %{
    "court-same" =>
      "On the 3 September, Mr Chard was found guilty via the Single Justice Procedure.",
    "court-other" =>
      "On the 3 September, Mr Chard was found guilty via the Single Justice Procedure.",
    "no-court-date" => "Mr Jones was fined £300 for fishing without a licence.",
    "no-court-date-odd" => "Mr Jones was fined £300 for fishing without a licence.",
    "round-up" =>
      "On the 3 September, Mr Chard was found guilty via the Single Justice Procedure."
  }

  defp fetchers do
    %{
      nrw_article: fn
        @base <> "gone" ->
          {:error, :not_live_or_archived}

        @base <> slug ->
          {:ok, %{publication_date: ~D[2024-10-02], content: Map.fetch!(@articles, slug)}}
      end
    }
  end

  defp nrw_case!(agency, offender, slug, date) do
    {:ok, c} =
      Enforcement.create_case(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: "nrw_#{Date.to_iso8601(date, :basic)}_#{slug}",
          url: @base <> slug,
          offence_hearing_date: date,
          offence_action_date: date
        },
        actor: test_actor()
      )

    c
  end

  setup do
    offender = offender()
    nrw = agency(:nrw)

    rows = %{
      confirmed: nrw_case!(nrw, offender, "court-same", ~D[2024-09-03]),
      corrected: nrw_case!(nrw, offender, "court-other", ~D[2024-10-02]),
      published: nrw_case!(nrw, offender, "no-court-date", ~D[2024-10-02]),
      odd: nrw_case!(nrw, offender, "no-court-date-odd", ~D[2024-08-01]),
      gone: nrw_case!(nrw, offender, "gone", ~D[2020-01-01])
    }

    %{rows: rows, ids: Enum.map(Map.values(rows), & &1.id), offender: offender, nrw: nrw}
  end

  test "gives each row one class, and a fix only for a different court date",
       %{rows: rows, ids: ids} do
    {checks, fixes} = DateBackfill.audit_nrw_hearing(ids, test_actor(), fetchers: fetchers())

    classes = Map.new(checks, &{&1.record.id, &1.class})

    assert classes == %{
             rows.confirmed.id => :confirmed,
             rows.corrected.id => :corrected,
             rows.published.id => :published,
             rows.odd.id => :gap,
             rows.gone.id => :gap
           }

    assert [fix] = fixes
    assert fix.record.id == rows.corrected.id

    assert fix.changes == %{
             offence_hearing_date: ~D[2024-09-03],
             offence_action_date: ~D[2024-09-03]
           }

    assert fix.source == "nrw-audit-court-date"

    assert %Check{reason: "article: :not_live_or_archived"} =
             Enum.find(checks, &(&1.record.id == rows.gone.id))
  end

  test "reads the DB only, and applying the fix changes only the corrected row's dates",
       %{rows: rows, ids: ids} do
    {_checks, fixes} = DateBackfill.audit_nrw_hearing(ids, test_actor(), fetchers: fetchers())

    before = read_all(ids)
    assert before == Map.new(Map.values(rows), &{&1.id, dates(&1)})

    assert {1, []} = DateBackfill.apply_fixes(fixes, test_actor())
    after_apply = read_all(ids)

    assert after_apply[rows.corrected.id] ==
             {~D[2024-09-03], ~D[2024-09-03], rows.corrected.regulator_id}

    assert Map.delete(after_apply, rows.corrected.id) == Map.delete(before, rows.corrected.id)
  end

  test "skips archived rows", %{rows: rows} do
    :ok = Ash.destroy(rows.corrected, actor: test_actor())

    {checks, fixes} =
      DateBackfill.audit_nrw_hearing([rows.corrected.id], test_actor(), fetchers: fetchers())

    assert checks == [] and fixes == []
  end

  test "audit_csv/1 has a line per row with its class", %{rows: rows, ids: ids} do
    {checks, _} = DateBackfill.audit_nrw_hearing(ids, test_actor(), fetchers: fetchers())
    csv = DateBackfill.audit_csv(checks)

    assert [header | lines] = String.split(csv, "\n", trim: true)
    assert header == "id,regulator_id,class,stored,published,court_date,reason,url"
    assert length(lines) == 5

    assert csv =~
             "#{rows.corrected.id},#{rows.corrected.regulator_id},corrected,2024-10-02,2024-10-02,2024-09-03,,"
  end

  defp read_all(ids) do
    Case
    |> Ash.Query.filter(id in ^ids)
    |> Ash.read!(actor: test_actor())
    |> Map.new(&{&1.id, dates(&1)})
  end

  defp dates(c), do: {c.offence_hearing_date, c.offence_action_date, c.regulator_id}

  test "a round-up article's court date corrects none of its cases when their dates differ",
       %{offender: offender, nrw: nrw} do
    a = nrw_case!(nrw, offender, "round-up", ~D[2024-04-01])

    {:ok, b} =
      Enforcement.create_case(
        %{
          agency_id: nrw.id,
          offender_id: offender.id,
          regulator_id: "nrw_20250331_round-up",
          url: a.url,
          offence_hearing_date: ~D[2025-03-31],
          offence_action_date: ~D[2025-03-31]
        },
        actor: test_actor()
      )

    {checks, fixes} =
      DateBackfill.audit_nrw_hearing([a.id, b.id], test_actor(), fetchers: fetchers())

    assert fixes == []
    assert Enum.all?(checks, &(&1.class == :gap and &1.reason =~ "round-up"))
  end
end
