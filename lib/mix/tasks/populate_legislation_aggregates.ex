defmodule Mix.Tasks.PopulateLegislationAggregates do
  @moduledoc """
  Populates denormalized aggregate fields on legislation table.

  This task calculates and populates:
  - total_offences: Count of all offences referencing this legislation
  - total_cases: Count of cases (via offences) using this legislation
  - total_notices: Count of notices (via offences) using this legislation
  - first_used_date: Earliest date from cases (offence_action_date) or notices (notice_date)
  - last_used_date: Latest date from cases (offence_action_date) or notices (notice_date)

  Usage:
    mix populate_legislation_aggregates
  """

  use Mix.Task
  require Logger

  @shortdoc "Populates aggregate fields on legislation from offences → cases/notices"

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")

    Logger.info("Starting legislation aggregates population...")

    # Get the Ecto repo
    repo = EhsEnforcement.Repo

    # Update aggregates using raw SQL for performance
    # Uses FULL OUTER JOIN pattern like offenders (cases + notices)
    {:ok, result} =
      repo.query("""
        UPDATE legislation l
        SET
          total_offences = COALESCE(case_stats.offence_count, 0) + COALESCE(notice_stats.offence_count, 0),
          total_cases = COALESCE(case_stats.case_count, 0),
          total_notices = COALESCE(notice_stats.notice_count, 0),
          first_used_date = LEAST(case_stats.first_case_date, notice_stats.first_notice_date),
          last_used_date = GREATEST(case_stats.last_case_date, notice_stats.last_notice_date)
        FROM
          (
            SELECT
              o.legislation_id,
              COUNT(DISTINCT o.id) as offence_count,
              COUNT(DISTINCT o.case_id) as case_count,
              MIN(c.offence_action_date) as first_case_date,
              MAX(c.offence_action_date) as last_case_date
            FROM offences o
            INNER JOIN cases c ON o.case_id = c.id
            WHERE c.offence_action_date IS NOT NULL
              AND o.archived_at IS NULL AND c.archived_at IS NULL
            GROUP BY o.legislation_id
          ) case_stats
        FULL OUTER JOIN
          (
            SELECT
              o.legislation_id,
              COUNT(DISTINCT o.id) as offence_count,
              COUNT(DISTINCT o.notice_id) as notice_count,
              MIN(n.notice_date) as first_notice_date,
              MAX(n.notice_date) as last_notice_date
            FROM offences o
            INNER JOIN notices n ON o.notice_id = n.id
            WHERE n.notice_date IS NOT NULL
              AND o.archived_at IS NULL AND n.archived_at IS NULL
            GROUP BY o.legislation_id
          ) notice_stats
        ON case_stats.legislation_id = notice_stats.legislation_id
        WHERE l.id = COALESCE(case_stats.legislation_id, notice_stats.legislation_id);
      """)

    Logger.info("Updated #{result.num_rows} legislation records with aggregate data")

    # Show summary
    {:ok, summary} =
      repo.query("""
        SELECT
          COUNT(*) as total_legislation,
          COUNT(*) FILTER (WHERE total_cases > 0) as legislation_with_cases,
          COUNT(*) FILTER (WHERE total_notices > 0) as legislation_with_notices,
          SUM(total_offences) as total_offences_sum,
          SUM(total_cases) as total_cases_sum,
          SUM(total_notices) as total_notices_sum
        FROM legislation;
      """)

    [row] = summary.rows
    [total, with_cases, with_notices, offences_sum, cases_sum, notices_sum] = row

    Logger.info("\n=== Summary ===")
    Logger.info("Total legislation: #{total}")
    Logger.info("Legislation used in cases: #{with_cases}")
    Logger.info("Legislation used in notices: #{with_notices}")
    Logger.info("Total offences recorded: #{offences_sum}")
    Logger.info("Total cases recorded: #{cases_sum}")
    Logger.info("Total notices recorded: #{notices_sum}")

    # Show top legislation by usage
    {:ok, top_legislation} =
      repo.query("""
        SELECT
          legislation_title,
          legislation_year,
          total_offences,
          total_cases,
          total_notices
        FROM legislation
        WHERE total_offences > 0
        ORDER BY total_offences DESC
        LIMIT 10;
      """)

    if length(top_legislation.rows) > 0 do
      Logger.info("\n=== Top 10 Most Referenced Legislation ===")

      Enum.each(top_legislation.rows, fn [title, year, offences, cases, notices] ->
        year_str = if year, do: " (#{year})", else: ""

        Logger.info(
          "#{title}#{year_str}: #{offences} offences (#{cases} cases, #{notices} notices)"
        )
      end)
    end

    Logger.info("\n✅ Legislation aggregates population complete!")
  end
end
