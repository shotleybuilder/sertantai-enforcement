defmodule EhsEnforcement.Enforcement.Releases.Checks do
  @moduledoc """
  The release check set (`admin-production-split.md` §4.4, step 2).

  Each check runs against the frozen items, not the live tables, and returns
  `{:pass | :warn | :block, detail}`; `detail` is stored on the release as
  JSON. The set is versioned: it starts strict, and is relaxed only by a code
  change that bumps `version/0`.

  A check gets a context map:
  - `:items`: every item;
  - `:by_table`: `%{table => %{upsert: [item], delete: [item]}}`;
  - `:published`: `%{table => %{row_id => published record}}` for the batch's
    rows that are already published;
  - `:actor`.
  """

  alias EhsEnforcement.Enforcement.Releases.{Draft, Published}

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

  @doc "The check set's version, recorded on each release."
  def version, do: @version

  @doc "The checks, in the order they run."
  def checks, do: @checks

  @doc ~s(Runs every check: `%{name => %{"result" => level, "detail" => detail}}`.)
  @spec run([struct()], term()) :: map()
  def run(items, actor) do
    context = context(items, actor)

    Map.new(@checks, fn check ->
      {result, detail} = check.run(context)
      {check.name(), %{"result" => Atom.to_string(result), "detail" => detail}}
    end)
  end

  @doc "Builds the context the checks share."
  @spec context([struct()], term()) :: map()
  def context(items, actor) do
    by_table =
      Map.new(Draft.resources(), fn {table, _} ->
        table_items = Enum.filter(items, &(&1.source_table == table))

        {table,
         %{
           upsert: Enum.filter(table_items, &(&1.op == :upsert)),
           delete: Enum.filter(table_items, &(&1.op == :delete))
         }}
      end)

    published =
      Map.new(Draft.resources(), fn {table, resource} ->
        %{upsert: upserts, delete: deletes} = Map.fetch!(by_table, table)
        ids = Enum.map(upserts ++ deletes, & &1.row_id)
        {table, Published.rows_by_id(resource, ids, actor)}
      end)

    %{items: items, by_table: by_table, published: published, actor: actor}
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
