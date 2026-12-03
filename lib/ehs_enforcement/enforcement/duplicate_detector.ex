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

  @doc """
  Find duplicate notices based on regulator_id + agency_id.

  A true duplicate is defined as notices with the same regulator_id within the same agency.
  This matches the unique constraint: (regulator_id, agency_id).
  """
  def find_duplicate_notices(actor) do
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

  @doc """
  The duplicate-case groups (same agency and trimmed `regulator_id`) that
  include at least one of `ids`: the same groups `find_duplicate_cases/1`
  finds that touch them, without reading the whole table. For a release's
  batch (Releases.Checks.Duplicates, #38). Rows carry only `id`,
  `agency_id` and `regulator_id`.
  """
  @spec find_duplicate_cases_among([Ecto.UUID.t()], term()) ::
          {:ok, [[struct()]]} | {:error, term()}
  def find_duplicate_cases_among(ids, actor) do
    fields = [:id, :agency_id, :regulator_id]

    with {:ok, batch} <- read_chunked(ids, &by_ids(Case, &1, fields), actor),
         keys = batch |> Enum.map(&regulator_key/1) |> Enum.reject(&is_nil/1) |> Enum.uniq(),
         {:ok, matches} <- read_by_trimmed(Case, :regulator_id, keys, fields, actor) do
      {:ok, groups_by(matches, &regulator_key/1)}
    end
  rescue
    error -> {:error, error}
  end

  @doc """
  The duplicate-notice groups that include at least one of `ids`: the groups
  `find_duplicate_notices/1` finds (same agency and `regulator_id`, or same
  `regulator_ref_number`, overlaps removed) that touch them, without reading
  the whole table (#38). It reads the batch's matches, then one hop further
  (the matches' other keys), so every group overlapping a touching group is
  there when overlaps are removed.
  """
  @spec find_duplicate_notices_among([Ecto.UUID.t()], term()) ::
          {:ok, [[struct()]]} | {:error, term()}
  def find_duplicate_notices_among(ids, actor) do
    fields = [:id, :agency_id, :regulator_id, :regulator_ref_number]
    batch_ids = MapSet.new(ids)

    with {:ok, batch} <- read_chunked(ids, &by_ids(Notice, &1, fields), actor),
         {:ok, matches} <- notices_sharing_keys(batch, fields, actor),
         {:ok, hop} <- notices_sharing_keys(matches, fields, actor) do
      notices = Enum.uniq_by(hop, & &1.id)

      groups =
        remove_overlapping_groups(
          groups_by(notices, &regulator_key/1) ++ groups_by(notices, &ref_key/1)
        )

      {:ok,
       Enum.filter(groups, fn group -> Enum.any?(group, &MapSet.member?(batch_ids, &1.id)) end)}
    end
  rescue
    error -> {:error, error}
  end

  defp notices_sharing_keys(notices, fields, actor) do
    regulator_keys =
      notices |> Enum.map(&regulator_key/1) |> Enum.reject(&is_nil/1) |> Enum.uniq()

    ref_keys = notices |> Enum.map(&ref_key/1) |> Enum.reject(&is_nil/1) |> Enum.uniq()

    with {:ok, by_regulator} <-
           read_by_trimmed(Notice, :regulator_id, regulator_keys, fields, actor),
         {:ok, by_ref} <-
           read_chunked(
             ref_keys,
             &(Notice
               |> Ash.Query.filter(fragment("trim(?)", regulator_ref_number) in ^&1)
               |> Ash.Query.select(fields)),
             actor
           ) do
      {:ok, by_regulator ++ by_ref}
    end
  end

  # Rows whose trimmed `field` is one of the keys' values, kept only where
  # the whole key (agency and value) is one of `keys`.
  defp read_by_trimmed(resource, field, keys, fields, actor) do
    wanted = MapSet.new(keys)
    values = keys |> Enum.map(&elem(&1, 1)) |> Enum.uniq()

    with {:ok, rows} <-
           read_chunked(
             values,
             &(resource
               |> Ash.Query.filter(fragment("trim(?)", ^Ash.Expr.ref(field)) in ^&1)
               |> Ash.Query.select(fields)),
             actor
           ) do
      {:ok, Enum.filter(rows, &MapSet.member?(wanted, regulator_key(&1)))}
    end
  end

  defp by_ids(resource, ids, fields),
    do: resource |> Ash.Query.filter(id in ^ids) |> Ash.Query.select(fields)

  defp groups_by(rows, key_fun) do
    rows
    |> Enum.uniq_by(& &1.id)
    |> Enum.group_by(key_fun)
    |> Enum.reject(fn {key, _} -> is_nil(key) end)
    |> Enum.map(fn {_key, group} -> group end)
    |> Enum.filter(&match?([_, _ | _], &1))
  end

  # The keys find_duplicate_cases/1 and find_duplicate_notices/1 group by; nil
  # where they skip the row.
  defp regulator_key(%{regulator_id: id, agency_id: agency})
       when is_binary(id) and not is_nil(agency) do
    case String.trim(id) do
      "" -> nil
      trimmed -> {agency, trimmed}
    end
  end

  defp regulator_key(_row), do: nil

  defp ref_key(%{regulator_ref_number: ref}) when is_binary(ref) do
    case String.trim(ref) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp ref_key(_row), do: nil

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
