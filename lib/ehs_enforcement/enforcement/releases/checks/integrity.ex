defmodule EhsEnforcement.Enforcement.Releases.Checks.Integrity do
  @moduledoc """
  No orphans, across the batch plus the published copy. Any failure blocks:
  - every foreign key of an upsert points at an upsert in the batch or a live
    published row that the batch doesn't delete;
  - no delete leaves a live child behind: a published child the batch neither
    deletes nor upserts (an upsert re-points it, as an offender merge does,
    and is judged by its own row), or a child upserted under the deleted parent.
  """
  @behaviour EhsEnforcement.Enforcement.Releases.Checks

  alias EhsEnforcement.Enforcement.Releases.{Checks, Draft, Published}

  # child table => [{foreign key, parent table}]
  @foreign_keys %{
    "cases" => [{"agency_id", "agencies"}, {"offender_id", "offenders"}],
    "notices" => [{"agency_id", "agencies"}, {"offender_id", "offenders"}],
    "offences" => [
      {"case_id", "cases"},
      {"notice_id", "notices"},
      {"legislation_id", "legislation"}
    ]
  }

  @doc "The foreign keys per table, `[{key, parent table}]`: an item keeps these from its row."
  def foreign_keys, do: @foreign_keys

  @impl true
  def name, do: "integrity"

  @impl true
  def run(%{by_table: by_table, actor: actor}) do
    upserted = ids_by_table(by_table, :upsert)
    deleted = ids_by_table(by_table, :delete)

    orphans = orphans(by_table, upserted, deleted, actor)
    stranded = stranded(by_table, deleted, actor)

    level = if orphans == [] and stranded == [], do: :pass, else: :block

    {level,
     %{
       "orphans" => length(orphans),
       "orphan_examples" => Checks.sample(orphans),
       "stranded_children" => length(stranded),
       "stranded_examples" => Checks.sample(stranded)
     }}
  end

  defp ids_by_table(by_table, op) do
    Map.new(by_table, fn {table, ops} ->
      {table, ops |> Map.fetch!(op) |> MapSet.new(& &1.row_id)}
    end)
  end

  # Upserts whose parent is neither upserted in the batch nor live in public.
  defp orphans(by_table, upserted, deleted, actor) do
    Enum.flat_map(@foreign_keys, fn {table, keys} ->
      upserts = by_table |> Map.fetch!(table) |> Map.fetch!(:upsert)

      Enum.flat_map(keys, fn {key, parent} ->
        refs = for item <- upserts, id = item.row[key], not is_nil(id), do: {item.row_id, id}

        outside =
          refs
          |> Enum.map(&elem(&1, 1))
          |> Enum.reject(&MapSet.member?(upserted[parent], &1))
          |> Enum.uniq()

        live =
          parent
          |> Draft.resource!()
          |> Published.rows_by_id(outside, actor)
          |> Map.keys()
          |> MapSet.new()
          |> MapSet.difference(deleted[parent])

        for {row_id, id} <- refs,
            not MapSet.member?(upserted[parent], id),
            not MapSet.member?(live, id),
            do: %{"table" => table, "row_id" => row_id, "missing" => "#{parent}:#{id}"}
      end)
    end)
  end

  # Deleted parents that keep a live child.
  defp stranded(by_table, deleted, actor) do
    Enum.flat_map(@foreign_keys, fn {table, keys} ->
      resource = Draft.resource!(table)
      upserts = by_table |> Map.fetch!(table) |> Map.fetch!(:upsert)
      upserted_ids = MapSet.new(upserts, & &1.row_id)

      Enum.flat_map(keys, fn {key, parent} ->
        gone = MapSet.to_list(deleted[parent])

        published_children =
          resource
          |> Published.pairs_where_in(String.to_existing_atom(key), gone, actor)
          |> Enum.reject(fn {child_id, _} ->
            MapSet.member?(deleted[table], child_id) or MapSet.member?(upserted_ids, child_id)
          end)

        batch_children =
          for item <- upserts,
              MapSet.member?(deleted[parent], item.row[key]),
              do: {item.row_id, item.row[key]}

        for {child_id, parent_id} <- Enum.uniq(published_children ++ batch_children),
            do: %{"parent" => "#{parent}:#{parent_id}", "child" => "#{table}:#{child_id}"}
      end)
    end)
  end
end
