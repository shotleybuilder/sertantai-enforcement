defmodule EhsEnforcement.Enforcement.Releases.Chunks do
  @moduledoc """
  Reads a query a chunk at a time, by keyset on one ordered field, so a release
  never holds a whole table (#38, session 2026-12-02-release-streaming).

  Each chunk is one read: `key > last` (after the first), sorted by `key`,
  limited to the chunk size. The query keeps its own action, filters and
  actor. `key` must be unique within the query (`id`, or an item's `row_id`
  within one release table); a uuid orders byte-wise in Postgres, the same as
  its string in Elixir.
  """

  require Ash.Query

  @size 1_000

  @doc "The default chunk size."
  @spec size() :: pos_integer()
  def size, do: @size

  @doc "A lazy stream of chunks (lists of records) of `query`, by `key`."
  @spec stream(Ash.Query.t(), atom(), pos_integer()) :: Enumerable.t()
  def stream(query, key \\ :id, size \\ @size) do
    Stream.unfold(:start, fn
      :done ->
        nil

      last ->
        rows =
          query
          |> after_key(key, last)
          |> Ash.Query.sort([{key, :asc}])
          |> Ash.Query.limit(size)
          |> Ash.read!()

        cond do
          rows == [] -> nil
          length(rows) < size -> {rows, :done}
          true -> {rows, rows |> List.last() |> Map.fetch!(key)}
        end
    end)
  end

  defp after_key(query, _key, :start), do: query
  defp after_key(query, key, last), do: Ash.Query.filter(query, ^Ash.Expr.ref(key) > ^last)
end
