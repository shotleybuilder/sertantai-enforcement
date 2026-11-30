defmodule EhsEnforcement.Enforcement.Releases.Checks.Duplicates do
  @moduledoc """
  `DuplicateDetector` finds no duplicate group that touches the batch's cases,
  notices or offenders. A group that does, or a detector error, blocks.

  The detector scans `workbench` (offenders capped at 500 rows), so a group
  is reported when any of its members is in the batch.
  """
  @behaviour EhsEnforcement.Enforcement.Releases.Checks

  alias EhsEnforcement.Enforcement.DuplicateDetector
  alias EhsEnforcement.Enforcement.Releases.Checks

  @detectors [
    {"cases", :find_duplicate_cases},
    {"notices", :find_duplicate_notices},
    {"offenders", :find_duplicate_offenders}
  ]

  @impl true
  def name, do: "duplicates"

  @impl true
  def run(%{by_table: by_table, actor: actor}) do
    results =
      Enum.map(@detectors, fn {table, finder} ->
        batch = by_table |> Map.fetch!(table) |> Map.fetch!(:upsert) |> MapSet.new(& &1.row_id)
        {table, groups_touching(apply(DuplicateDetector, finder, [actor]), batch)}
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

  defp groups_touching({:ok, groups}, batch) do
    {:ok,
     groups
     |> Enum.map(fn group -> Enum.map(group, & &1.id) end)
     |> Enum.filter(fn ids -> Enum.any?(ids, &MapSet.member?(batch, &1)) end)}
  end

  defp groups_touching({:error, error}, _batch), do: {:error, error}
end
