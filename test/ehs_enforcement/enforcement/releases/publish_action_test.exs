defmodule EhsEnforcement.Enforcement.Releases.PublishActionTest do
  @moduledoc "The shared resources' :publish upsert (admin-production-split.md §4.4, step 4)."
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases.{Frozen, Published}

  defp publish!(resource, record) do
    Published.with_published(fn ->
      resource
      |> Ash.Changeset.for_create(:publish, %{row: Frozen.freeze(record)}, actor: test_actor())
      |> Ash.create!(return_notifications?: true)
      |> elem(0)
    end)
  end

  defp published(resource, id),
    do: Published.with_published(fn -> Ash.get!(resource, id, actor: test_actor()) end)

  test "a published row matches its frozen copy, id and timestamps included" do
    agency = agency()
    offender = offender()
    legislation = legislation()
    case_record = case_for(agency, offender)
    notice = notice_for(agency, offender)
    offence = offence_for(%{case_id: case_record.id}, legislation)

    for {resource, record} <- [
          {Enforcement.Agency, agency},
          {Enforcement.Offender, offender},
          {Enforcement.Legislation, legislation},
          {Enforcement.Case, case_record},
          {Enforcement.Notice, notice},
          {Enforcement.Offence, offence}
        ] do
      publish!(resource, record)

      assert Frozen.freeze(published(resource, record.id)) == Frozen.freeze(record),
             "#{inspect(resource)} differs from its frozen copy"
    end
  end

  test "publishing again replaces the published row" do
    offender = offender()
    publish!(Enforcement.Offender, offender)

    {:ok, changed} =
      Enforcement.update_offender(offender, %{address: "2 New Road"}, actor: test_actor())

    publish!(Enforcement.Offender, changed)

    assert published(Enforcement.Offender, offender.id).address == "2 New Road"
    assert Frozen.freeze(published(Enforcement.Offender, offender.id)) == Frozen.freeze(changed)
  end

  test "writes public only: the workbench row is untouched" do
    offender = offender()
    publish!(Enforcement.Offender, %{offender | name: "Only In Public Ltd"})

    assert published(Enforcement.Offender, offender.id).name == "Only In Public Ltd"
    assert Ash.get!(Enforcement.Offender, offender.id, actor: test_actor()).name == offender.name
  end
end
