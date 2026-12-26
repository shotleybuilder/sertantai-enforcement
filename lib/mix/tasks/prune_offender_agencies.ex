defmodule Mix.Tasks.PruneOffenderAgencies do
  @shortdoc "Remove offender agencies with no records; archive offenders with none"
  @moduledoc """
  Removes each agency an offender has no live case or notice from, and
  archives (soft-deletes) the offenders with no live records at all (#34). The
  reverse of `mix populate_offender_agencies`. Safe to re-run; a second run
  finds nothing.

  The work is `EhsEnforcement.Enforcement.OffenderAgencies.prune/1`: one read
  per resource, then one atomic `:remove_agency` per stale agency, which
  re-checks for a live record, and one `destroy` per offender with none.
  An archived offender comes back with `:unarchive`.

  Usage:
    mix prune_offender_agencies

  Options:
    --dry-run    Count without making changes
    --limit N    Handle at most N offenders of each kind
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

    case OffenderAgencies.prune(actor: actor(), dry_run: dry_run, limit: opts[:limit]) do
      {:ok, result} ->
        seconds = (System.monotonic_time(:millisecond) - started) / 1000

        Logger.info(
          "Stale agencies: #{result.pairs} on #{result.offenders} offenders; " <>
            "updated: #{result.updated}. Offenders with no records: #{result.no_records}; " <>
            "archived: #{result.archived}; skipped: #{result.skipped}; " <>
            "errors: #{length(result.errors)}; #{seconds}s"
        )

        for {name, agencies} <- result.sample do
          Logger.info("  e.g. #{name} - #{inspect(agencies)}")
        end

        for {offender_id, error} <- result.errors do
          Logger.error("  #{offender_id}: #{inspect(error)}")
        end

        if result.errors != [], do: exit({:shutdown, 1})

      {:error, error} ->
        Logger.error("Prune failed: #{inspect(error)}")
        exit({:shutdown, 1})
    end
  end

  defp actor, do: EhsEnforcement.Admin.Actor.system("mix:prune_offender_agencies")
end
