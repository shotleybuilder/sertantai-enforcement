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

  Options:
    --report PATH    The CSV report (default: backfill_dates.csv in the system tmp dir)
    --apply          Write the fixes
    --archive FILE   With --apply: first archive the case ids in FILE (one per
                     line; reviewed as not prosecutions)
  """

  use Mix.Task
  require Logger

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Scraping.DateBackfill

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.start")

    {opts, _args} =
      OptionParser.parse!(args, strict: [report: :string, apply: :boolean, archive: :string])

    report = opts[:report] || Path.join(System.tmp_dir!(), "backfill_dates.csv")
    actor = Actor.system("mix:backfill_dates")

    if opts[:apply] && opts[:archive], do: archive(opts[:archive], actor)

    {fixes, gaps} = DateBackfill.plan(actor)
    File.write!(report, DateBackfill.report_csv(fixes, gaps))

    for {{table, agency, source}, n} <- Enum.sort(DateBackfill.summary(fixes, gaps)) do
      Logger.info("  #{table} #{agency} #{source}: #{n}")
    end

    Logger.info("Fixes: #{length(fixes)}; gaps: #{length(gaps)}; report: #{report}")

    if opts[:apply] do
      {updated, errors} = DateBackfill.apply_fixes(fixes, actor)
      Logger.info("Updated: #{updated}; errors: #{length(errors)}")
      for {id, error} <- errors, do: Logger.error("  #{id}: #{inspect(error)}")
      if errors != [], do: exit({:shutdown, 1})
    else
      Logger.info("DRY RUN: nothing written. Re-run with --apply to write the fixes.")
    end
  end

  defp archive(path, actor) do
    ids = path |> File.read!() |> String.split(~r/\s+/, trim: true)
    {archived, errors} = DateBackfill.archive_cases(ids, actor)
    Logger.info("Archived: #{archived} of #{length(ids)}; errors: #{length(errors)}")
    for {id, error} <- errors, do: Logger.error("  #{id}: #{inspect(error)}")
    if errors != [], do: exit({:shutdown, 1})
  end
end
