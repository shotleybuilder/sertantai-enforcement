defmodule EhsEnforcement.Enforcement.Releases.Checks.Duplicates do
  @moduledoc """
  `DuplicateDetector` finds no duplicate group that touches the batch's cases,
  notices or offenders. A group that does, or a detector error, blocks.

  Cases and notices: the detector scans `workbench`, and a group is reported
  when any of its members is in the batch. Offenders (check set v2): the
  same-name groups that include a batch offender, across the whole table.
  """
  @behaviour EhsEnforcement.Enforcement.Releases.Checks

  alias EhsEnforcement.Enforcement.DuplicateDetector
  alias EhsEnforcement.Enforcement.Releases.Checks

  @detectors [
    {"cases", :find_duplicate_cases},
    {"notices", :find_duplicate_notices},
    {"offenders", :find_duplicate_offenders_among}
  ]

  @impl true
  def name, do: "duplicates"

  @impl true
  def run(%{by_table: by_table, actor: actor}) do
    results =
      Enum.map(@detectors, fn {table, finder} ->
        batch = by_table |> Map.fetch!(table) |> Map.fetch!(:upsert) |> MapSet.new(& &1.row_id)
        {table, groups_touching(detect(finder, batch, actor), batch)}
      end)

    errors = for {table, {:error, error}} <- results, do: "#{table}: #{inspect(error)}"
    groups = for {table, {:ok, groups}} <- results, group <- groups, do: {table, group}

    level = if errors == [] and groups == [], do: :pass, else: :block

    {level,
     %{
       "groups" => length(groups),
       "examples" =>
         groups |> Checks.sample() |> Enum.map(fn {t, ids} -> %{"table" => t, "ids" => ids} end),
       "errors" => errors
     }}
  end

  defp detect(:find_duplicate_offenders_among, batch, actor),
    do: DuplicateDetector.find_duplicate_offenders_among(MapSet.to_list(batch), actor)

  defp detect(finder, _batch, actor), do: apply(DuplicateDetector, finder, [actor])

  defp groups_touching({:ok, groups}, batch) do
    {:ok,
     groups
     |> Enum.map(fn group -> Enum.map(group, & &1.id) end)
     |> Enum.filter(fn ids -> Enum.any?(ids, &MapSet.member?(batch, &1)) end)}
  end

  defp groups_touching({:error, error}, _batch), do: {:error, error}
end
