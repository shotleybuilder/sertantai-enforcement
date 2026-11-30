defmodule EhsEnforcement.Enforcement.DuplicateDetector do
  @moduledoc """
  Handles duplicate detection logic for enforcement records.
  """

  alias EhsEnforcement.Enforcement.{Case, Notice, Offender}
  require Ash.Query

  @doc """
  Find duplicate cases based on regulator_id + agency_id.

  A true duplicate is defined as cases with the same regulator_id within the same agency.
  This matches the unique constraint: (regulator_id, agency_id).
  """
  def find_duplicate_cases(actor) do
    try do
      # Load cases with offender and agency relationships for display in UI
      query = Case |> Ash.Query.load([:offender, :agency])

      # Find cases with same regulator_id within the same agency
      duplicates =
        case Ash.read(query, actor: actor) do
          {:ok, cases} ->
            cases
            |> Enum.filter(fn case ->
              case.regulator_id && String.trim(case.regulator_id) != "" && case.agency_id
            end)
            |> Enum.group_by(fn case ->
              {case.agency_id, String.trim(case.regulator_id)}
            end)
            |> Enum.filter(fn {_key, cases} -> length(cases) > 1 end)
            |> Enum.map(fn {_key, cases} -> cases end)

          {:error, _error} ->
            []
        end

      {:ok, duplicates}
    rescue
      error ->
        {:error, error}
    end
  end

  @doc """
  Find duplicate notices based on regulator_id + agency_id.

  A true duplicate is defined as notices with the same regulator_id within the same agency.
  This matches the unique constraint: (regulator_id, agency_id).
  """
  def find_duplicate_notices(actor) do
    try do
      # Load notices with offender and agency relationships for display in UI
      query = Notice |> Ash.Query.load([:offender, :agency])

      # Strategy 1: Find notices with same regulator_id within the same agency
      regulator_id_duplicates =
        case Ash.read(query, actor: actor) do
          {:ok, notices} ->
            notices
            |> Enum.filter(fn notice ->
              notice.regulator_id && String.trim(notice.regulator_id) != "" && notice.agency_id
            end)
            |> Enum.group_by(fn notice ->
              {notice.agency_id, String.trim(notice.regulator_id)}
            end)
            |> Enum.filter(fn {_key, notices} -> length(notices) > 1 end)
            |> Enum.map(fn {_key, notices} -> notices end)

          {:error, _error} ->
            []
        end

      # Strategy 2: Find notices with same regulator_ref_number (if available)
      ref_number_duplicates =
        case Ash.read(query, actor: actor) do
          {:ok, notices} ->
            notices
            |> Enum.filter(fn notice ->
              notice.regulator_ref_number && String.trim(notice.regulator_ref_number) != ""
            end)
            |> Enum.group_by(fn notice -> String.trim(notice.regulator_ref_number) end)
            |> Enum.filter(fn {_ref, notices} -> length(notices) > 1 end)
            |> Enum.map(fn {_ref, notices} -> notices end)

          {:error, _error} ->
            []
        end

      # Combine all duplicate groups and remove overlaps
      all_duplicates = regulator_id_duplicates ++ ref_number_duplicates

      unique_groups = remove_overlapping_groups(all_duplicates)

      {:ok, unique_groups}
    rescue
      error ->
        {:error, error}
    end
  end

  @doc """
  Same-name offender groups (case-insensitive, trimmed) that include at least
  one of `ids`, searched across the whole table: no row cap. For a release's
  batch (Releases.Checks.Duplicates).
  """
  @spec find_duplicate_offenders_among([Ecto.UUID.t()], term()) ::
          {:ok, [[Offender.t()]]} | {:error, term()}
  def find_duplicate_offenders_among(ids, actor) do
    with {:ok, names} <- read_chunked(ids, &Ash.Query.filter(Offender, id in ^&1), actor),
         keys = names |> Enum.map(&name_key(&1.name)) |> Enum.reject(&(&1 == "")) |> Enum.uniq(),
         {:ok, matches} <-
           read_chunked(
             keys,
             &Ash.Query.filter(Offender, fragment("lower(trim(?))", name) in ^&1),
             actor
           ) do
      {:ok,
       matches
       |> Enum.uniq_by(& &1.id)
       |> Enum.group_by(&name_key(&1.name))
       |> Map.values()
       |> Enum.filter(&match?([_, _ | _], &1))}
    end
  end

  @chunk 1_000

  defp read_chunked(values, query_for, actor) do
    values
    |> Enum.chunk_every(@chunk)
    |> Enum.reduce_while({:ok, []}, fn chunk, {:ok, acc} ->
      case chunk |> query_for.() |> Ash.read(actor: actor) do
        {:ok, rows} -> {:cont, {:ok, rows ++ acc}}
        error -> {:halt, error}
      end
    end)
  end

  defp name_key(nil), do: ""
  defp name_key(name), do: name |> String.trim() |> String.downcase()

  @doc """
  Find duplicate offenders using multiple strategies.
  """
  def find_duplicate_offenders(actor) do
    try do
      # Use a more efficient query with limit and timeout
      # Smaller limit for offenders
      query = Offender |> Ash.Query.limit(500)

      case Ash.read(query, actor: actor, timeout: 15_000) do
        {:ok, offenders} ->
          # Strategy 1: Find offenders with exact name matches (case-insensitive)
          name_duplicates =
            offenders
            |> Enum.filter(fn offender -> offender.name && String.trim(offender.name) != "" end)
            |> Enum.group_by(fn offender -> String.downcase(String.trim(offender.name)) end)
            |> Enum.filter(fn {_key, group} -> length(group) > 1 end)
            |> Enum.map(fn {_key, group} -> group end)

          # Skip fuzzy matching for now as it's computationally expensive
          # Can be re-enabled later with better algorithms

          {:ok, name_duplicates}

        {:error, error} ->
          {:error, error}
      end
    rescue
      error -> {:error, error}
    end
  end

  # Private helper functions

  defp remove_overlapping_groups(groups) do
    # Remove duplicate groups where cases appear in multiple groups
    # Keep the largest group for each case
    case_to_group = %{}

    groups
    |> Enum.with_index()
    |> Enum.reduce(case_to_group, fn {group, index}, acc ->
      Enum.reduce(group, acc, fn case, inner_acc ->
        case_id = case.id

        existing_group_size =
          case Map.get(inner_acc, case_id) do
            {_, size} -> size
            nil -> 0
          end

        if length(group) > existing_group_size do
          Map.put(inner_acc, case_id, {index, length(group)})
        else
          inner_acc
        end
      end)
    end)
    |> Map.values()
    |> Enum.map(fn {index, _size} -> index end)
    |> Enum.uniq()
    |> Enum.map(fn index -> Enum.at(groups, index) end)
    |> Enum.filter(fn group -> group != nil end)
  end
end
