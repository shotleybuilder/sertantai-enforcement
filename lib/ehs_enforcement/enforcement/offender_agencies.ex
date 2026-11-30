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

  require Ash.Query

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
        if opts[:dry_run], do: {0, []}, else: add_all(gaps, actor)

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

  defp add_all(gaps, actor) do
    Enum.reduce(gaps, {0, []}, fn {offender, names}, {updated, errors} ->
      case add_names(offender, names, actor) do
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
