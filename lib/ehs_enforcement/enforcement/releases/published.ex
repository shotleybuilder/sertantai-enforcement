defmodule EhsEnforcement.Enforcement.Releases.Published do
  @moduledoc """
  Reads of `public`, the published copy, from the admin image
  (`admin-production-split.md` §4.3, the Publish pattern).

  `with_published/1` runs a function in a transaction whose `search_path` is
  `public, extensions`, so the unqualified Ash queries inside it resolve to
  `public`. It sets the previous path back before it returns, because inside
  an enclosing transaction (Publish's, or the test sandbox's) `SET LOCAL`
  would otherwise outlive it. If the function raises, the rollback undoes
  `SET LOCAL` instead.

  Inside it, don't load relationships or aggregates: AshPostgres names their
  subqueries' schema from `Repo.default_prefix/0`, which is `workbench` in the
  admin image. Checks only read here; Publish and Rollback write, through `Releases.Apply`.
  """

  require Ash.Query

  alias EhsEnforcement.Repo

  @chunk 5_000
  @timeout :timer.minutes(2)

  @doc "Runs `fun` with `search_path = public, extensions`; returns its result."
  @spec with_published((-> result)) :: result when result: term()
  def with_published(fun) do
    {:ok, result} =
      Repo.transaction(
        fn ->
          %{rows: [[previous]]} = Repo.query!("SHOW search_path")
          _ = Repo.query!("SET LOCAL search_path = public, extensions")
          result = fun.()
          # Only on success: if fun raises, the transaction (or the savepoint,
          # inside an enclosing one) rolls back, and that undoes SET LOCAL too.
          _ = Repo.query!("SELECT set_config('search_path', $1, true)", [previous])
          result
        end,
        timeout: @timeout
      )

    result
  end

  @doc "The live published rows of `resource` with the given ids, as a map by id."
  @spec rows_by_id(Ash.Resource.t(), [Ecto.UUID.t()], term()) :: %{Ecto.UUID.t() => struct()}
  def rows_by_id(_resource, [], _actor), do: %{}

  def rows_by_id(resource, ids, actor) do
    with_published(fn ->
      ids
      |> Enum.uniq()
      |> Enum.chunk_every(@chunk)
      |> Enum.flat_map(fn chunk ->
        resource
        |> Ash.Query.filter(id in ^chunk)
        |> Ash.read!(actor: actor)
      end)
      |> Map.new(&{&1.id, &1})
    end)
  end

  @doc ~s(The live published rows of `resource` whose `field` is one of `values`, as `{id, value}`.)
  @spec pairs_where_in(Ash.Resource.t(), atom(), [Ecto.UUID.t()], term()) ::
          [{Ecto.UUID.t(), Ecto.UUID.t()}]
  def pairs_where_in(_resource, _field, [], _actor), do: []

  def pairs_where_in(resource, field, values, actor) do
    with_published(fn ->
      values
      |> Enum.uniq()
      |> Enum.chunk_every(@chunk)
      |> Enum.flat_map(fn chunk ->
        resource
        |> Ash.Query.filter(^Ash.Expr.ref(field) in ^chunk)
        |> Ash.Query.select([:id, field])
        |> Ash.read!(actor: actor)
        |> Enum.map(&{&1.id, Map.fetch!(&1, field)})
      end)
    end)
  end

  @doc "The number of live published rows of `resource`."
  @spec count(Ash.Resource.t(), term()) :: non_neg_integer()
  def count(resource, actor) do
    with_published(fn -> Ash.count!(resource, actor: actor) end)
  end
end
