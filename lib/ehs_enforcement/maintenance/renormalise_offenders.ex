defmodule EhsEnforcement.Maintenance.RenormaliseOffenders do
  @moduledoc """
  Rewrites every live offender's `normalized_name` under the current rule
  (`Offender.normalize_company_name/1`), merging the twins that collide
  (#37; session 2026-12-06, cutover fixes).

  Older rows kept `normalized_name` from an older rule (`… ltd`); the current
  rule writes `… limited`, so the matcher missed them and a re-scrape minted a
  same-name twin, which blocks a release's `duplicates` check.

  Only offenders without a company number are grouped: they are the ones the
  `:unique_name` identity covers. A group whose members share the new value is
  merged into its oldest member through `Offender :sync_and_merge_duplicates`,
  which moves the children and archives the rest. Then each row still under an
  old value is updated through `Offender :update`, which re-normalises it.
  """

  alias EhsEnforcement.Enforcement.Offender

  @type plan :: %{stale: [Offender.t()], groups: [[Offender.t()]]}

  @doc """
  What a run would do: `stale` are the live offenders whose stored value
  differs from the current rule; `groups` are the sets (oldest first) that
  would share one value afterwards.
  """
  @spec plan(term()) :: plan()
  def plan(actor) do
    offenders =
      Offender
      |> Ash.Query.for_read(:read, %{}, actor: actor)
      |> Ash.Query.select([
        :id,
        :name,
        :normalized_name,
        :company_registration_number,
        :inserted_at
      ])
      |> Ash.read!()

    stale = Enum.filter(offenders, &(&1.normalized_name != wanted(&1)))

    groups =
      offenders
      |> Enum.filter(&(&1.company_registration_number in [nil, ""]))
      |> Enum.group_by(&wanted/1)
      |> Map.values()
      |> Enum.filter(&match?([_, _ | _], &1))
      |> Enum.map(&Enum.sort_by(&1, fn o -> o.inserted_at end, NaiveDateTime))

    %{stale: stale, groups: groups}
  end

  @doc """
  Merges the groups, then re-normalises the stale rows. Returns the counts, or
  the first error with the offender it failed on.
  """
  @spec run(plan(), term()) :: {:ok, map()} | {:error, term()}
  def run(%{stale: stale, groups: groups}, actor) do
    with {:ok, merged} <- merge_all(groups, actor),
         {:ok, updated} <- update_all(stale, merged, actor) do
      {:ok, %{merged_groups: length(groups), archived: MapSet.size(merged), updated: updated}}
    end
  end

  defp merge_all(groups, actor) do
    Enum.reduce_while(groups, {:ok, MapSet.new()}, fn [master | twins], {:ok, gone} ->
      ids = Enum.map(twins, & &1.id)

      # The plan selected a few fields; the merge needs the whole row.
      with {:ok, full} <- Ash.get(Offender, master.id, actor: actor),
           {:ok, _} <-
             Ash.update(full, %{duplicate_ids: ids},
               action: :sync_and_merge_duplicates,
               actor: actor
             ) do
        {:cont, {:ok, MapSet.union(gone, MapSet.new(ids))}}
      else
        {:error, error} -> {:halt, {:error, {master.id, error}}}
      end
    end)
  end

  # Merged-away twins are archived, so they're skipped; a master is reloaded
  # (the merge changed it) before its own update.
  defp update_all(stale, gone, actor) do
    stale
    |> Enum.reject(&MapSet.member?(gone, &1.id))
    |> Enum.reduce_while({:ok, 0}, fn offender, {:ok, n} ->
      with {:ok, fresh} <- Ash.get(Offender, offender.id, actor: actor),
           {:ok, _} <- Ash.update(fresh, %{name: fresh.name}, action: :update, actor: actor) do
        {:cont, {:ok, n + 1}}
      else
        {:error, error} -> {:halt, {:error, {offender.id, error}}}
      end
    end)
  end

  defp wanted(offender), do: Offender.normalize_company_name(offender.name)
end
