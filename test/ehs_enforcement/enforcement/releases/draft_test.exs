defmodule EhsEnforcement.Enforcement.Releases.DraftTest do
  @moduledoc "The draft that freezes a batch (admin-production-split.md §4.4, step 1)."
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures
  import EhsEnforcement.ReleaseFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Frozen, ReleaseHold}

  setup do
    agency = agency()
    offender = offender()
    case_record = case_for(agency, offender)
    %{agency: agency, offender: offender, case_record: case_record}
  end

  describe "a first draft" do
    test "freezes every row, with hashes that verify after the JSONB round trip", ctx do
      release = draft!()
      items = items!(release)

      assert release.status == :draft
      assert release.drafted_by_login == "system:test"
      assert is_integer(release.sample_seed)

      assert Enum.sort(Enum.map(items, &{&1.source_table, &1.row_id})) ==
               Enum.sort([
                 {"agencies", ctx.agency.id},
                 {"offenders", ctx.offender.id},
                 {"cases", ctx.case_record.id}
               ])

      assert Enum.all?(items, &(Frozen.hash(&1.row) == &1.sha256))
      assert Releases.verify_hash(release, test_actor()) == :ok
      assert release.counts["cases"] == %{"upsert" => 1}

      case_item = item_for(release, "cases", ctx.case_record.id)
      assert case_item.row["regulator_id"] == "ARC-C-1"
      assert case_item.row["offence_fine"] == "1000.00"
    end

    test "makes an archived row a delete item", ctx do
      archive!(ctx.case_record)
      release = draft!()

      assert item_for(release, "cases", ctx.case_record.id).op == :delete
      assert item_for(release, "offenders", ctx.offender.id).op == :upsert
    end

    test "is refused while another release is open" do
      release = draft!()

      assert {:error, {:release_open, id, :draft}} = Releases.draft(test_actor())
      assert id == release.id
    end

    test "refuses an empty batch" do
      release = draft!()
      set_status!(release, :published)

      assert Releases.draft(test_actor()) == {:error, :nothing_to_release}
    end

    test "needs an actor" do
      assert {:error, %Ash.Error.Forbidden{}} = Releases.draft(nil)
    end
  end

  test "edit_after_draft_not_published", ctx do
    first = draft!()
    before = item_for(first, "cases", ctx.case_record.id)

    {:ok, _edited} =
      Enforcement.update_case_from_scraping(
        ctx.case_record,
        %{offence_result: "Edited after the draft"},
        actor: test_actor()
      )

    # The frozen copy is untouched, and still verifies.
    assert item_for(first, "cases", ctx.case_record.id).row == before.row
    assert before.row["offence_result"] != "Edited after the draft"
    assert Releases.verify_hash(first, test_actor()) == :ok

    # The edit goes into the next release.
    set_status!(first, :published)
    second = draft!()

    assert item_for(second, "cases", ctx.case_record.id).row["offence_result"] ==
             "Edited after the draft"

    refute item_for(second, "agencies", ctx.agency.id)
    assert DateTime.compare(second.watermark, first.watermark) == :gt
  end

  test "cleared_hold_redrafted_below_watermark", ctx do
    first = draft!()
    first = set_status!(first, :published)

    # Held after a rollback, then cleared by a person: the row is below the
    # watermark, but goes into the next draft.
    hold = hold!(first, "cases", ctx.case_record.id)

    {:ok, cleared} =
      hold |> Ash.Changeset.for_update(:clear, %{}, actor: admin()) |> Ash.update()

    assert cleared.status == :cleared
    assert cleared.cleared_by_login == "tester"
    assert DateTime.compare(ctx.case_record.updated_at, first.watermark) != :gt

    second = draft!()

    assert item_for(second, "cases", ctx.case_record.id)
    refute item_for(second, "offenders", ctx.offender.id)
    # A cleared hold below the watermark never lowers it.
    assert second.watermark == first.watermark
  end

  test "an active hold keeps a changed row out", ctx do
    first = draft!() |> set_status!(:published)
    hold!(first, "offenders", ctx.offender.id)

    {:ok, _} =
      Enforcement.update_offender(ctx.offender, %{address: "1 New Street"}, actor: test_actor())

    {:ok, _} =
      Enforcement.update_case_from_scraping(ctx.case_record, %{offence_result: "Changed"},
        actor: test_actor()
      )

    second = draft!()

    refute item_for(second, "offenders", ctx.offender.id)
    assert item_for(second, "cases", ctx.case_record.id)
  end

  test "only an admin clears a hold", ctx do
    hold = hold!(draft!(), "cases", ctx.case_record.id)

    assert {:error, %Ash.Error.Forbidden{}} =
             hold |> Ash.Changeset.for_update(:clear, %{}, actor: test_actor()) |> Ash.update()

    assert Ash.get!(ReleaseHold, hold.id, actor: test_actor()).status == :active
  end
end
