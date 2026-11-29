defmodule EhsEnforcement.Enforcement.ArchivalTest do
  @moduledoc """
  Destroy archives the six shared resources (admin-production-split.md §4.4):
  the row stays, with `archived_at` set, and every read path hides it.
  """
  use EhsEnforcement.DataCase, async: false

  require Ash.Query
  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement.{
    Agency,
    Case,
    Legislation,
    Notice,
    Offence,
    Offender
  }

  alias EhsEnforcement.Repo

  defp row_in_workbench(table, id) do
    %{rows: rows} =
      Ecto.Adapters.SQL.query!(
        Repo,
        "SELECT archived_at IS NOT NULL FROM workbench.#{table} WHERE id = $1",
        [Ecto.UUID.dump!(id)]
      )

    rows
  end

  # One record of each resource, with nothing hanging off it.
  defp leaf(Agency), do: {agency(:ea), "agencies"}
  defp leaf(Offender), do: {offender("Leaf Offender Ltd"), "offenders"}
  defp leaf(Legislation), do: {legislation("Leaf Act", 1999), "legislation"}
  defp leaf(Case), do: {case_for(agency(), offender()), "cases"}
  defp leaf(Notice), do: {notice_for(agency(), offender()), "notices"}

  defp leaf(Offence) do
    {offence_for(%{case_id: case_for(agency(), offender()).id}, legislation()), "offences"}
  end

  for resource <- [Agency, Offender, Legislation, Case, Notice, Offence] do
    describe "#{inspect(resource)}" do
      @resource resource

      test "destroy archives the row" do
        {record, table} = leaf(@resource)
        archive!(record)

        assert row_in_workbench(table, record.id) == [[true]]
      end

      test "destroy bumps updated_at (step 6's draft rule reads it)" do
        {record, _table} = leaf(@resource)
        archive!(record)

        archived = read_archived(@resource, record.id)
        assert DateTime.compare(archived.updated_at, record.updated_at) == :gt
      end

      test "reads and get hide it" do
        {record, _table} = leaf(@resource)
        archive!(record)

        refute Enum.any?(Ash.read!(@resource, actor: test_actor()), &(&1.id == record.id))
        assert {:error, %Ash.Error.Invalid{}} = Ash.get(@resource, record.id, actor: test_actor())
        assert read_archived(@resource, record.id).id == record.id
      end

      test "unarchive restores it" do
        {record, _table} = leaf(@resource)
        archive!(record)

        assert {:ok, restored} = unarchive(@resource, record.id)
        assert is_nil(restored.archived_at)
        assert {:ok, _} = Ash.get(@resource, record.id, actor: test_actor())
      end

      test "purge deletes it" do
        {record, table} = leaf(@resource)
        :ok = record |> Ash.Changeset.for_destroy(:purge) |> Ash.destroy!(actor: test_actor())

        assert row_in_workbench(table, record.id) == []
      end
    end
  end

  describe "loads and aggregates" do
    test "hide archived children" do
      agency = agency()
      offender = offender()
      live = case_for(agency, offender, "LIVE-1")
      gone = case_for(agency, offender, "GONE-1")
      archive!(gone)

      loaded = Ash.load!(agency, [:cases, :total_cases, :total_fines], actor: test_actor())

      assert Enum.map(loaded.cases, & &1.id) == [live.id]
      assert loaded.total_cases == 1
      assert Decimal.equal?(loaded.total_fines, live.offence_fine)

      offender = Ash.load!(offender, [:cases], actor: test_actor())
      assert Enum.map(offender.cases, & &1.id) == [live.id]
    end
  end
end
