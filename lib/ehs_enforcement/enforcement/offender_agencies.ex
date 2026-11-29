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

  alias EhsEnforcement.Enforcement.{Agency, Offender}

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
end
