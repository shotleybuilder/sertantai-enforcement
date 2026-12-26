defmodule EhsEnforcement.Enforcement.OffenderAgencies do
  @moduledoc """
  Keeps an offender's denormalised `agencies` up to date as cases and notices
  are created (session 2026-11-29-offender-agencies-pool, #26).

  Case's and Notice's `:create` call `add/3` from an `after_action`, so it runs
  in the create's transaction, as the create's actor. It adds the agency's name
  with Offender's atomic `:add_agency`. A failed update fails the create, so a
  record never lands without its offender's agency.

  It replaced a process spawned per record that read every case and notice,
  which ran the DB pool dry during scrapes.
  """

  alias EhsEnforcement.Enforcement.{Agency, Case, Notice, Offender}

  @doc """
  Adds `record`'s agency name to its offender's `agencies`; returns `{:ok, record}`.

  The actor is the one the create ran with. A changeset built with
  `for_create/3` and no actor, then passed to `Ash.create(actor: ...)`, binds
  the change context's actor at build time (nil), so the run-time actor is
  read from the changeset first, as Ash's own internals do.
  """
  @spec add(record, Ash.Changeset.t(), Ash.Resource.Change.Context.t()) ::
          {:ok, record} | {:error, term()}
        when record: map()
  def add(record, changeset, context) do
    do_add(record, changeset.context[:private][:actor] || context.actor)
  end

  defp do_add(%{offender_id: offender_id, agency_id: agency_id} = record, actor)
       when is_binary(offender_id) and is_binary(agency_id) do
    with {:ok, agency} <- Ash.get(Agency, agency_id, actor: actor),
         {:ok, offender} <- Ash.get(Offender, offender_id, actor: actor),
         {:ok, _offender} <-
           Ash.update(offender, %{agency_name: agency.name}, action: :add_agency, actor: actor) do
      {:ok, record}
    end
  end

  defp do_add(record, _actor), do: {:ok, record}

  @doc """
  Adds every agency an offender has live cases or notices from to its
  `agencies`, and never removes one (#30). For offenders whose rows predate
  `add/3`, or whose update the old per-record spawn dropped.

  It reads Agency, Case, Notice and Offender once each, selecting only the ids
  it needs, then adds each missing (offender, agency name) pair with the atomic
  `:add_agency`, so a scrape running at the same time can't lose an agency.

  Options:
    * `:actor` (required)
    * `:dry_run` - count the gaps, write nothing (default `false`)
    * `:limit` - fix at most this many offenders

  Returns `{:ok, %{offenders: n, pairs: n, updated: n, errors: [...], sample: [...]}}`,
  where `offenders` and `pairs` count the gaps found and `updated` the
  offenders written.
  """
  @spec backfill(keyword()) :: {:ok, map()} | {:error, term()}
  def backfill(opts) do
    actor = Keyword.fetch!(opts, :actor)

    with {:ok, wanted} <- wanted_agencies(actor),
         {:ok, offenders} <- read(Offender, [:id, :name, :agencies], actor) do
      gaps =
        offenders
        |> Enum.flat_map(fn offender ->
          held = MapSet.new(offender.agencies || [])

          wanted
          |> Map.get(offender.id, MapSet.new())
          |> MapSet.difference(held)
          |> Enum.sort()
          |> case do
            [] -> []
            missing -> [{offender, missing}]
          end
        end)
        |> maybe_limit(opts[:limit])

      {updated, errors} =
        if opts[:dry_run], do: {0, []}, else: change_all(gaps, &add_names(&1, &2, actor))

      {:ok,
       %{
         offenders: length(gaps),
         pairs: gaps |> Enum.map(fn {_, names} -> length(names) end) |> Enum.sum(),
         updated: updated,
         errors: errors,
         sample: gaps |> Enum.take(5) |> Enum.map(fn {o, names} -> {o.name, names} end)
       }}
    end
  end

  @doc """
  The reverse of `backfill/1` (#34): removes each agency an offender has no
  live case or notice from, and archives the offenders with no live records at
  all.

  It reads Agency, Case, Notice and Offender once each, as `backfill/1` does.
  Each removal is Offender's atomic `:remove_agency`, which re-checks for a
  live record in SQL, and each archive is a soft `destroy`, which refuses
  while live children reference the offender. So a scrape running at the same
  time can't lose an agency or an offender; a refused archive counts as
  `skipped`, not as an error.

  Options:
    * `:actor` (required)
    * `:dry_run` - count, write nothing (default `false`)
    * `:limit` - handle at most this many offenders of each kind

  Returns `{:ok, %{offenders: n, pairs: n, updated: n, no_records: n,
  archived: n, skipped: n, errors: [...], sample: [...]}}`: `offenders` and
  `pairs` count the stale agencies found on offenders that have records,
  `updated` the offenders written, and `no_records` the offenders with no
  live records, of which `archived` were archived and `skipped` refused.
  """
  @spec prune(keyword()) :: {:ok, map()} | {:error, term()}
  def prune(opts) do
    actor = Keyword.fetch!(opts, :actor)

    with {:ok, wanted} <- wanted_agencies(actor),
         {:ok, offenders} <- read(Offender, [:id, :name, :agencies], actor) do
      {with_records, no_records} = Enum.split_with(offenders, &is_map_key(wanted, &1.id))

      extras =
        with_records
        |> Enum.flat_map(fn offender ->
          (offender.agencies || [])
          |> MapSet.new()
          |> MapSet.difference(Map.fetch!(wanted, offender.id))
          |> Enum.sort()
          |> case do
            [] -> []
            stale -> [{offender, stale}]
          end
        end)
        |> maybe_limit(opts[:limit])

      no_records = maybe_limit(no_records, opts[:limit])

      {updated, remove_errors} =
        if opts[:dry_run], do: {0, []}, else: change_all(extras, &remove_names(&1, &2, actor))

      {archived, skipped, archive_errors} =
        if opts[:dry_run], do: {0, 0, []}, else: archive_all(no_records, actor)

      {:ok,
       %{
         offenders: length(extras),
         pairs: extras |> Enum.map(fn {_, names} -> length(names) end) |> Enum.sum(),
         updated: updated,
         no_records: length(no_records),
         archived: archived,
         skipped: skipped,
         errors: remove_errors ++ archive_errors,
         sample: extras |> Enum.take(5) |> Enum.map(fn {o, names} -> {o.name, names} end)
       }}
    end
  end

  defp remove_names(offender, names, actor) do
    Enum.reduce_while(names, :ok, fn name, :ok ->
      case Ash.update(offender, %{agency_name: name}, action: :remove_agency, actor: actor) do
        {:ok, _offender} -> {:cont, :ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp archive_all(offenders, actor) do
    {archived, skipped, errors} =
      Enum.reduce(offenders, {0, 0, []}, fn offender, {archived, skipped, errors} ->
        case Ash.destroy(offender, actor: actor) do
          :ok ->
            {archived + 1, skipped, errors}

          {:error, error} ->
            if live_children?(error),
              do: {archived, skipped + 1, errors},
              else: {archived, skipped, [{offender.id, error} | errors]}
        end
      end)

    {archived, skipped, Enum.reverse(errors)}
  end

  # Offender's `NoLiveChildren` guard refuses an offender that live cases,
  # notices or match reviews still reference: e.g. one a scrape gave a record
  # meanwhile.
  defp live_children?(error) do
    error
    |> Ash.Error.to_error_class()
    |> Map.get(:errors, [])
    |> Enum.any?(&(Exception.message(&1) =~ "still reference it"))
  end

  # %{offender_id => MapSet of agency names} over live cases and notices
  defp wanted_agencies(actor) do
    with {:ok, agencies} <- read(Agency, [:id, :name], actor),
         {:ok, cases} <- read(Case, [:offender_id, :agency_id], actor),
         {:ok, notices} <- read(Notice, [:offender_id, :agency_id], actor) do
      names = Map.new(agencies, &{&1.id, &1.name})

      wanted =
        Enum.reduce(cases ++ notices, %{}, fn
          %{offender_id: o, agency_id: a}, acc when is_binary(o) and is_map_key(names, a) ->
            Map.update(acc, o, MapSet.new([names[a]]), &MapSet.put(&1, names[a]))

          _record, acc ->
            acc
        end)

      {:ok, wanted}
    end
  end

  defp read(resource, fields, actor) do
    resource |> Ash.Query.select(fields) |> Ash.read(actor: actor)
  end

  defp maybe_limit(gaps, nil), do: gaps
  defp maybe_limit(gaps, limit), do: Enum.take(gaps, limit)

  # Applies `fun.(offender, names)` to each {offender, names}; counts the
  # offenders written and collects the errors.
  defp change_all(pairs, fun) do
    Enum.reduce(pairs, {0, []}, fn {offender, names}, {updated, errors} ->
      case fun.(offender, names) do
        :ok -> {updated + 1, errors}
        {:error, error} -> {updated, [{offender.id, error} | errors]}
      end
    end)
    |> then(fn {updated, errors} -> {updated, Enum.reverse(errors)} end)
  end

  defp add_names(offender, names, actor) do
    Enum.reduce_while(names, :ok, fn name, :ok ->
      case Ash.update(offender, %{agency_name: name}, action: :add_agency, actor: actor) do
        {:ok, _offender} -> {:cont, :ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end
end
