defmodule EhsEnforcement.ArchivalFixtures do
  @moduledoc """
  Small fixtures for the archival tests (session 2026-11-29-admin-split-archival).
  """
  import EhsEnforcement.TestActor

  alias EhsEnforcement.Enforcement

  def agency(code \\ :hse) do
    {:ok, agency} =
      Enforcement.create_agency(%{code: code, name: "Agency #{code}"}, actor: test_actor())

    agency
  end

  def offender(name \\ "Archival Test Ltd") do
    {:ok, offender} =
      Enforcement.create_offender(%{name: name, local_authority: "Leeds"}, actor: test_actor())

    offender
  end

  def case_for(agency, offender, regulator_id \\ "ARC-C-1") do
    {:ok, case_record} =
      Enforcement.create_case(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: regulator_id,
          offence_fine: Decimal.new("1000.00"),
          offence_action_date: Date.utc_today()
        },
        actor: test_actor()
      )

    case_record
  end

  def notice_for(agency, offender, regulator_id \\ "ARC-N-1") do
    {:ok, notice} =
      Enforcement.create_notice(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: regulator_id,
          offence_action_date: Date.utc_today()
        },
        actor: test_actor()
      )

    notice
  end

  def legislation(title \\ "Archival Test Act", year \\ 2001) do
    {:ok, legislation} =
      Enforcement.create_legislation(
        %{
          legislation_title: title,
          legislation_year: year,
          legislation_type: :act
        },
        actor: test_actor()
      )

    legislation
  end

  def offence_for(parent_attrs, legislation, sequence \\ 1) do
    {:ok, offence} =
      Enforcement.create_offence(
        Map.merge(
          %{
            legislation_id: legislation.id,
            offence_description: "breach #{sequence}",
            sequence_number: sequence
          },
          parent_attrs
        ),
        actor: test_actor()
      )

    offence
  end

  @doc "Archives with the default destroy (ash_archival)."
  def archive!(record),
    do: :ok = Ash.destroy!(record, actor: EhsEnforcement.Admin.Actor.system("test"))

  @doc "Reads one row through :read_archived, which sees archived rows."
  def read_archived(resource, id) do
    require Ash.Query

    resource
    |> Ash.Query.for_read(:read_archived)
    |> Ash.Query.filter(id == ^id)
    |> Ash.read_one!(actor: test_actor())
  end

  def unarchive(resource, id) do
    resource
    |> read_archived(id)
    |> Ash.Changeset.for_update(:unarchive, %{})
    |> Ash.update(actor: test_actor())
  end
end
