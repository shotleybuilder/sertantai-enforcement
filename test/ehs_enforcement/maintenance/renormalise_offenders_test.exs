defmodule EhsEnforcement.Maintenance.RenormaliseOffendersTest do
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement.{Notice, Offender}
  alias EhsEnforcement.Maintenance.RenormaliseOffenders

  # A row written under the old rule: the create action normalises, so the
  # stale value is forced afterwards (update_statistics accepts no input).
  defp stale!(offender, value) do
    offender
    |> Ash.Changeset.for_update(:update_statistics, %{}, actor: test_actor())
    |> Ash.Changeset.force_change_attribute(:normalized_name, value)
    |> Ash.update!()
  end

  test "merges the twins a re-normalise would collide, re-normalises the rest, and a rerun does nothing" do
    agency = agency(:hse)
    old = "Twin Builders Ltd" |> offender() |> stale!("twin builders ltd")
    twin = offender("Twin Builders Limited")
    notice = notice_for(agency, twin, "RN-1")
    solo = "Solo Works Ltd" |> offender() |> stale!("solo works ltd")

    plan = RenormaliseOffenders.plan(test_actor())

    assert plan.stale |> Enum.map(& &1.id) |> Enum.sort() == Enum.sort([old.id, solo.id])
    assert [[%{id: master}, %{id: merged}]] = plan.groups
    assert {master, merged} == {old.id, twin.id}

    assert {:ok, %{merged_groups: 1, archived: 1, updated: 2}} =
             RenormaliseOffenders.run(plan, test_actor())

    assert {:ok, kept} = Ash.get(Offender, old.id, actor: test_actor())
    assert kept.normalized_name == "twin builders limited"
    assert {:error, _} = Ash.get(Offender, twin.id, actor: test_actor())
    assert {:ok, %{offender_id: moved}} = Ash.get(Notice, notice.id, actor: test_actor())
    assert moved == old.id

    assert {:ok, %{normalized_name: "solo works limited"}} =
             Ash.get(Offender, solo.id, actor: test_actor())

    assert %{stale: [], groups: []} = RenormaliseOffenders.plan(test_actor())
  end
end
