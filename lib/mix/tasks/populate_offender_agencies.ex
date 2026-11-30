defmodule Mix.Tasks.PopulateOffenderAgencies do
  @shortdoc "Add missing agencies to offenders from their cases and notices"
  @moduledoc """
  Adds every agency an offender has live cases or notices from to its
  `agencies`. It never removes one. Safe to re-run; a second run finds nothing.

  The work is `EhsEnforcement.Enforcement.OffenderAgencies.backfill/1`: one
  read per resource, then one atomic `:add_agency` per missing agency (#30).

  Usage:
    mix populate_offender_agencies

  Options:
    --dry-run    Count the gaps without making changes
    --limit N    Fix at most N offenders
  """

  use Mix.Task
  require Logger

  alias EhsEnforcement.Enforcement.OffenderAgencies

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.start")

    {opts, _args} =
      OptionParser.parse!(args,
        strict: [dry_run: :boolean, limit: :integer],
        aliases: [d: :dry_run, l: :limit]
      )

    dry_run = Keyword.get(opts, :dry_run, false)
    if dry_run, do: Logger.info("DRY RUN: no changes will be made")

    started = System.monotonic_time(:millisecond)

    case OffenderAgencies.backfill(actor: actor(), dry_run: dry_run, limit: opts[:limit]) do
      {:ok, result} ->
        seconds = (System.monotonic_time(:millisecond) - started) / 1000

        Logger.info(
          "Offenders missing agencies: #{result.offenders} (#{result.pairs} agencies); " <>
            "updated: #{result.updated}; errors: #{length(result.errors)}; #{seconds}s"
        )

        for {name, agencies} <- result.sample do
          Logger.info("  e.g. #{name} + #{inspect(agencies)}")
        end

        for {offender_id, error} <- result.errors do
          Logger.error("  #{offender_id}: #{inspect(error)}")
        end

        if result.errors != [], do: exit({:shutdown, 1})

      {:error, error} ->
        Logger.error("Backfill failed: #{inspect(error)}")
        exit({:shutdown, 1})
    end
  end

  # Run by hand, with no person behind it: a system actor (admin-production-split.md §4.6)
  defp actor, do: EhsEnforcement.Admin.Actor.system("mix:populate_offender_agencies")
end
