defmodule EhsEnforcement.Enforcement.Releases.Checks do
  @moduledoc """
  The release check set (`admin-production-split.md` §4.4, step 2).

  Each check runs against the frozen items, not the live tables, and returns
  `{:pass | :warn | :block, detail}`; `detail` is stored on the release as
  JSON. The set is versioned: it starts strict, and is relaxed only by a code
  change that bumps `version/0`.

  A check gets a context map, built a chunk at a time so no table is held
  whole (#38):
  - `:by_table`: `%{table => %{upsert: [item], delete: [item]}}`, each item
    slimmed to `source_table`, `row_id`, `op` and its `row`'s foreign keys
    (`Integrity.foreign_keys/0`);
  - `:published_ids`: `%{table => MapSet}` of the batch's row ids already
    published;
  - `:scans`: `%{check name => [finding]}` from the checks that need each
    full row (`scan/3`), run per chunk against the chunk's published rows;
  - `:actor`.
  """

  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Chunks, Draft, Published}

  alias EhsEnforcement.Enforcement.Releases.Checks.{
    Ai,
    Counts,
    Duplicates,
    Integrity,
    Regressions,
    ReviewQueues,
    Validity
  }

  # v2 (2026-11-30): duplicates reads every offender, not the first 500.
  # v3 (2026-11-30): integrity skips a published child the batch re-points (a merge).
  @version 3
  @checks [Counts, Validity, Integrity, Duplicates, ReviewQueues, Ai, Regressions]

  @callback name() :: String.t()
  @callback run(map()) :: {:pass | :warn | :block, map()}

  @doc """
  For a check that needs each full row: its findings for one chunk of a
  table's items, given the chunk's published rows (`%{row_id => record}`).
  `run/1` then reads them from `context.scans[name]`.
  """
  @callback scan(String.t(), [map()], %{String.t() => struct()}) :: [map()]
  @optional_callbacks scan: 3

  @doc "The check set's version, recorded on each release."
  def version, do: @version

  @doc "The checks, in the order they run."
  def checks, do: @checks

  @doc ~s(Runs every check on in-memory items: `%{name => %{"result" => level, "detail" => detail}}`.)
  @spec run([map()], term()) :: map()
  def run(items, actor), do: items |> context(actor) |> run_context()

  @doc "Runs every check on a release's stored items, a chunk at a time."
  @spec run_release(Ash.Resource.Record.t(), term()) :: map()
  def run_release(release, actor), do: release |> release_context(actor) |> run_context()

  defp run_context(context) do
    Map.new(@checks, fn check ->
      {result, detail} = check.run(context)
      {check.name(), %{"result" => Atom.to_string(result), "detail" => detail}}
    end)
  end

  @doc "Builds the context the checks share, from in-memory items."
  @spec context([map()], term()) :: map()
  def context(items, actor) do
    Draft.resources()
    |> Enum.flat_map(fn {table, _} ->
      items
      |> Enum.filter(&(&1.source_table == table))
      |> Enum.chunk_every(Chunks.size())
      |> Enum.map(&{table, &1})
    end)
    |> build(actor)
  end

  @doc "Builds the context from a release's stored items, streamed per table."
  @spec release_context(Ash.Resource.Record.t(), term()) :: map()
  def release_context(release, actor) do
    Draft.resources()
    |> Stream.flat_map(fn {table, _} ->
      release |> Releases.stream_items(table, actor) |> Stream.map(&{table, &1})
    end)
    |> build(actor)
  end

  defp scanners,
    do: Enum.filter(@checks, &(Code.ensure_loaded?(&1) and function_exported?(&1, :scan, 3)))

  # Every list is built as reversed chunks, then put back in order: the
  # examples a check samples come out in the order the items were read.
  defp build(chunks, actor) do
    tables = Enum.map(Draft.resources(), &elem(&1, 0))
    per_table = fn value -> Map.new(tables, &{&1, value}) end

    acc = %{
      upsert: per_table.([]),
      delete: per_table.([]),
      published_ids: per_table.(MapSet.new()),
      scans: Map.new(scanners(), &{&1.name(), per_table.([])})
    }

    acc =
      Enum.reduce(chunks, acc, fn {table, chunk}, acc -> add_chunk(acc, table, chunk, actor) end)

    in_order = fn chunks -> chunks |> Enum.reverse() |> Enum.concat() end

    %{
      by_table:
        Map.new(tables, fn table ->
          {table, %{upsert: in_order.(acc.upsert[table]), delete: in_order.(acc.delete[table])}}
        end),
      published_ids: acc.published_ids,
      # Findings per check, tables in the order a map of them iterates (the
      # order the checks used before #38).
      scans:
        Map.new(acc.scans, fn {name, by_table} ->
          {name,
           by_table |> Enum.sort() |> Enum.flat_map(fn {_t, chunks} -> in_order.(chunks) end)}
        end),
      actor: actor
    }
  end

  defp add_chunk(acc, table, chunk, actor) do
    live = Published.rows_by_id(Draft.resource!(table), Enum.map(chunk, & &1.row_id), actor)
    keys = Map.get(Integrity.foreign_keys(), table, []) |> Enum.map(&elem(&1, 0))

    {upserts, deletes} =
      chunk
      |> Enum.map(
        &%{source_table: table, row_id: &1.row_id, op: &1.op, row: Map.take(&1.row, keys)}
      )
      |> Enum.split_with(&(&1.op == :upsert))

    scans =
      Map.new(acc.scans, fn {name, by_table} ->
        check = Enum.find(@checks, &(&1.name() == name))
        {name, Map.update!(by_table, table, &[check.scan(table, chunk, live) | &1])}
      end)

    %{
      upsert: Map.update!(acc.upsert, table, &[upserts | &1]),
      delete: Map.update!(acc.delete, table, &[deletes | &1]),
      published_ids:
        Map.update!(acc.published_ids, table, &MapSet.union(&1, MapSet.new(Map.keys(live)))),
      scans: scans
    }
  end

  @doc "The worst of several levels."
  @spec worst([:pass | :warn | :block]) :: :pass | :warn | :block
  def worst(levels) do
    cond do
      :block in levels -> :block
      :warn in levels -> :warn
      true -> :pass
    end
  end

  @doc "Keeps a detail list short enough to store and show."
  @spec sample(list(), pos_integer()) :: list()
  def sample(list, n \\ 20), do: Enum.take(list, n)
end
