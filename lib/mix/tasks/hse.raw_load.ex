defmodule Mix.Tasks.Hse.RawLoad do
  @shortdoc "Load HSE cases and notices from the raw store (tools/hse-pull)"
  @moduledoc """
  Loads the HSE raw store into the working copy through
  `EhsEnforcement.Scraping.Hse.RawLoader`, batch by batch, until there's
  nothing new; then prints the totals. The hourly `:load_hse_raw` job does the
  same, one batch at a time. It writes to the database.

  Usage:
    mix hse.raw_load [--store PATH] [--max-lines N] [--from-start]

  Options:
    --store PATH     The store (default: HSE_RAW_STORE, config :hse_raw_store)
    --max-lines N    Index lines per batch (default 2000)
    --from-start     Reset the cursor first and re-read every line (a reload;
                     cases and notices are updated, not duplicated)
  """

  use Mix.Task

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Scraping.Hse.RawLoader

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.start")

    {opts, _args} =
      OptionParser.parse!(args,
        strict: [store: :string, max_lines: :integer, from_start: :boolean]
      )

    store = opts[:store] || RawLoader.store()
    actor = Actor.system("mix:hse.raw_load")

    if is_nil(store), do: Mix.raise("No store: pass --store or set HSE_RAW_STORE")
    if opts[:from_start], do: :ok = RawLoader.reset(actor)

    totals = loop(store, actor, Keyword.take(opts, [:max_lines]), %{})
    Mix.shell().info("HSE raw load from #{store}: #{inspect(totals)}")
  end

  defp loop(store, actor, opts, totals) do
    case RawLoader.run(store, actor, opts) do
      {:ok, %{skipped: reason}} ->
        Mix.raise("Skipped: #{reason} (#{store})")

      {:ok, %{lines: 0} = batch} ->
        add(totals, batch)

      {:ok, batch} ->
        Mix.shell().info("batch: #{inspect(batch)}")
        loop(store, actor, opts, add(totals, batch))

      {:error, reason} ->
        Mix.raise("HSE raw load failed: #{inspect(reason)}")
    end
  end

  defp add(totals, batch) do
    batch
    |> Map.drop([:offset])
    |> Enum.reduce(Map.put(totals, :offset, batch.offset), fn {k, v}, acc ->
      Map.update(acc, k, v, &(&1 + v))
    end)
  end
end
