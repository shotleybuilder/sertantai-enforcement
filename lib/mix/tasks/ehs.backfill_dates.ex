defmodule Mix.Tasks.Ehs.BackfillDates do
  @shortdoc "Set the dates undated cases and notices are missing, from their sources"
  @moduledoc """
  Finds the dates live cases and notices are missing, from the sources their
  scrapers read, and sets them through `:correct_dates`
  (`EhsEnforcement.Scraping.DateBackfill`, step 6c). It never creates a row or
  changes a `regulator_id`.

  A dry run by default: it reads the DB and the sources and writes the report.

  Usage:
    mix ehs.backfill_dates [--report PATH] [--apply] [--archive FILE]
    mix ehs.backfill_dates --audit-nrw IDS_FILE [--report PATH] [--apply]

  Options:
    --report PATH    The CSV report (default: backfill_dates.csv in the system tmp dir)
    --apply          Write the fixes
    --archive FILE   With --apply: first archive the case ids in FILE (one per
                     line; reviewed as not prosecutions)
    --audit-nrw FILE Instead: check the stored hearing dates of the NRW cases
                     whose ids are in FILE (one per line) against their
                     articles (`DateBackfill.audit_nrw_hearing/3`). The report
                     has a line per row and its class; --apply writes only the
                     `corrected` rows' court dates
  """

  use Mix.Task
  require Logger

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Scraping.DateBackfill

  @impl Mix.Task
  def run(args) do
    # The task's own node runs no jobs: no queues, no plugins and no cron
    # leadership, so a dev server's Oban isn't joined and nothing scheduled
    # writes while the task reads and fetches.
    oban = Application.get_env(:ehs_enforcement, Oban, [])
    Application.put_env(:ehs_enforcement, Oban, Keyword.put(oban, :testing, :manual))
    Mix.Task.run("app.start")

    {opts, _args} =
      OptionParser.parse!(args,
        strict: [report: :string, apply: :boolean, archive: :string, audit_nrw: :string]
      )

    actor = Actor.system("mix:backfill_dates")

    if opts[:audit_nrw], do: audit_nrw(opts, actor), else: backfill(opts, actor)
  end

  defp backfill(opts, actor) do
    report = opts[:report] || Path.join(System.tmp_dir!(), "backfill_dates.csv")

    if opts[:apply] && opts[:archive], do: archive(opts[:archive], actor)

    {fixes, gaps} = DateBackfill.plan(actor)
    File.write!(report, DateBackfill.report_csv(fixes, gaps))

    for {{table, agency, source}, n} <- Enum.sort(DateBackfill.summary(fixes, gaps)) do
      Logger.info("  #{table} #{agency} #{source}: #{n}")
    end

    Logger.info("Fixes: #{length(fixes)}; gaps: #{length(gaps)}; report: #{report}")

    apply_or_dry_run(fixes, opts, actor)
  end

  defp audit_nrw(opts, actor) do
    report = opts[:report] || Path.join(System.tmp_dir!(), "nrw_hearing_audit.csv")
    ids = read_ids(opts[:audit_nrw])

    {checks, fixes} = DateBackfill.audit_nrw_hearing(ids, actor)
    File.write!(report, DateBackfill.audit_csv(checks))

    for {class, n} <- Enum.sort(Enum.frequencies_by(checks, & &1.class)) do
      Logger.info("  #{class}: #{n}")
    end

    Logger.info("Checked: #{length(checks)} of #{length(ids)} ids; report: #{report}")
    apply_or_dry_run(fixes, opts, actor)
  end

  defp apply_or_dry_run(fixes, opts, actor) do
    if opts[:apply] do
      {updated, errors} = DateBackfill.apply_fixes(fixes, actor)
      Logger.info("Updated: #{updated}; errors: #{length(errors)}")
      for {id, error} <- errors, do: Logger.error("  #{id}: #{inspect(error)}")
      if errors != [], do: exit({:shutdown, 1})
    else
      Logger.info("DRY RUN: nothing written. Re-run with --apply to write the fixes.")
    end
  end

  defp read_ids(path), do: path |> File.read!() |> String.split(~r/\s+/, trim: true)

  defp archive(path, actor) do
    ids = read_ids(path)
    {archived, errors} = DateBackfill.archive_cases(ids, actor)
    Logger.info("Archived: #{archived} of #{length(ids)}; errors: #{length(errors)}")
    for {id, error} <- errors, do: Logger.error("  #{id}: #{inspect(error)}")
    if errors != [], do: exit({:shutdown, 1})
  end
end
