defmodule Mix.Tasks.Ehs.RenormaliseOffenders do
  @shortdoc "Re-normalise offender names and merge the twins that collide (#37)"
  @moduledoc """
  Rewrites every live offender's `normalized_name` under the current rule and
  merges the twins that would share one value, through
  `EhsEnforcement.Maintenance.RenormaliseOffenders` (#37). A dry run by default:
  it prints what it would do and writes nothing.

  Usage:
    mix ehs.renormalise_offenders [--write]
  """

  use Mix.Task

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Maintenance.RenormaliseOffenders

  @impl Mix.Task
  def run(args) do
    {opts, _} = OptionParser.parse!(args, strict: [write: :boolean])
    Mix.Task.run("app.start")

    actor = Actor.system("mix:renormalise_offenders")
    plan = RenormaliseOffenders.plan(actor)

    Mix.shell().info("stale normalized_name: #{length(plan.stale)}")
    Mix.shell().info("groups to merge: #{length(plan.groups)}")

    for [master | twins] <- plan.groups do
      Mix.shell().info(
        "  keep #{master.id} (#{master.name}); merge #{Enum.map_join(twins, ", ", & &1.id)}"
      )
    end

    if opts[:write] do
      case RenormaliseOffenders.run(plan, actor) do
        {:ok, counts} -> Mix.shell().info("done: #{inspect(counts)}")
        {:error, reason} -> Mix.raise("stopped: #{inspect(reason)}")
      end
    end
  end
end
