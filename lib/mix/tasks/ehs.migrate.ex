defmodule Mix.Tasks.Ehs.Migrate do
  @shortdoc "Runs the migrations twice: into workbench, then into public"

  @moduledoc """
  Runs the one migration set once per schema, `workbench` then `public`, each
  with its own `search_path` (`EhsEnforcement.Release.migrate/1`,
  docs-dev/architecture/admin-production-split.md §4.3).

  `mix ecto.migrate`, `mix ash.migrate` and `mix test` are aliased to this task
  (`mix.exs`), so nothing runs a single pass by accident. It refuses a database
  that still has the old single-schema layout.

      mix ehs.migrate
      mix ehs.migrate --quiet
  """

  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args) do
    {opts, _rest, _invalid} = OptionParser.parse(args, strict: [quiet: :boolean])
    :ok = EhsEnforcement.Release.migrate(log: !opts[:quiet])
  end
end
