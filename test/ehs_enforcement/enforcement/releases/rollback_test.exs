defmodule EhsEnforcement.Enforcement.Releases.RollbackTest do
  @moduledoc "Rollback and holds (admin-production-split.md §4.4, step 5)."
  use EhsEnforcement.DataCase, async: false
  use Oban.Testing, repo: EhsEnforcement.Repo, prefix: "workbench"

  import EhsEnforcement.ArchivalFixtures
  import EhsEnforcement.ReleaseFixtures

  require Ash.Query

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Frozen, ReleaseHold, Workers}

  # Release 1 publishes an offender and 31 cases. Release 2 changes the
  # offender, deletes one case and adds one: a person approves it (one
  # delete in 31 warns), and it's published.
  setup do
    agency = agency()
    offender = offender()
    gone = case_for(agency, offender)
    cases!(agency, offender, 30)

    first = draft!() |> publish!()
    offender = Ash.get!(Enforcement.Offender, offender.id, actor: test_actor())
    gone_before = Frozen.freeze(published(Enforcement.Case, gone.id))

    {:ok, _} =
      Enforcement.update_offender(offender, %{address: "9 Changed Lane"}, actor: test_actor())

    archive!(gone)
    added = case_for(agency, offender, "ADDED-1")

    {:ok, held} = draft!() |> Releases.run_checks(test_actor())
    assert held.status == :awaiting_approval
    {:ok, approved} = Releases.approve(held, admin())
    {:ok, second} = Releases.publish(approved, test_actor())

    assert published(Enforcement.Offender, offender.id).address == "9 Changed Lane"
    refute published(Enforcement.Case, gone.id)
    assert published(Enforcement.Case, added.id)

    %{
      first: first,
      second: second,
      offender: offender,
      gone: gone,
      gone_before: gone_before,
      added: added
    }
  end

  defp holds do
    ReleaseHold |> Ash.Query.for_read(:active, %{}, actor: test_actor()) |> Ash.read!()
  end

  test "rollback_newest_restores_before_images", ctx do
    {:ok, rolled_back} = Releases.rollback(ctx.second, admin())

    assert rolled_back.status == :rolled_back
    assert rolled_back.rolled_back_by_login == "tester"
    assert rolled_back.rolled_back_at

    # Changed: reverted to the published row it replaced.
    assert Frozen.freeze(published(Enforcement.Offender, ctx.offender.id)) ==
             Frozen.freeze(ctx.offender)

    # Deleted: restored as it was published.
    assert Frozen.freeze(published(Enforcement.Case, ctx.gone.id)) == ctx.gone_before

    # New: removed.
    refute published(Enforcement.Case, ctx.added.id)

    # The metrics follow the restored data.
    assert published_count(Enforcement.Metrics) == 6

    # The workbench is untouched: rollback is about what tenants see.
    assert Ash.get!(Enforcement.Case, ctx.added.id, actor: test_actor())
  end

  test "rollback_older_refused", ctx do
    assert Releases.rollback(ctx.first, admin()) == {:error, :not_newest_release}
    assert reload!(ctx.first).status == :published

    # Once the newest is rolled back, the one before it is the newest.
    {:ok, _} = Releases.rollback(ctx.second, admin())

    assert {:error, {:not_published, :rolled_back}} =
             Releases.rollback(reload!(ctx.second), admin())

    assert {:ok, %{status: :rolled_back}} = Releases.rollback(reload!(ctx.first), admin())
  end

  test "rollback_creates_active_holds", ctx do
    {:ok, _} = Releases.rollback(ctx.second, admin())

    held = MapSet.new(holds(), &{&1.source_table, &1.row_id})
    expected = MapSet.new(items!(ctx.second), &{&1.source_table, &1.row_id})

    assert held == expected
    assert MapSet.member?(held, {"cases", ctx.added.id})
    assert Enum.all?(holds(), &(&1.release_id == ctx.second.id))
  end

  test "rescrape_does_not_clear_hold", ctx do
    {:ok, _} = Releases.rollback(ctx.second, admin())

    {:ok, _} =
      Enforcement.update_case_from_scraping(
        Ash.get!(Enforcement.Case, ctx.added.id, actor: test_actor()),
        %{offence_result: "Re-scraped"},
        actor: test_actor()
      )

    hold = Enum.find(holds(), &(&1.row_id == ctx.added.id))
    assert hold.status == :active

    # Every changed row is held, so there's nothing to release until a person
    # clears a hold.
    assert Releases.draft(test_actor()) == {:error, :nothing_to_release}

    {:ok, _} = hold |> Ash.Changeset.for_update(:clear, %{}, actor: admin()) |> Ash.update()
    release = draft!()

    assert item_for(release, "cases", ctx.added.id).row["offence_result"] == "Re-scraped"
    refute item_for(release, "offenders", ctx.offender.id)
  end

  test "only a person rolls back", ctx do
    assert Releases.rollback(ctx.second, test_actor()) == {:error, :rollback_needs_a_person}

    assert Releases.request_rollback(ctx.second, test_actor()) ==
             {:error, :rollback_needs_a_person}

    assert reload!(ctx.second).status == :published
  end

  test "the RollbackRelease job rolls back as the person who asked", ctx do
    {:ok, _job} = Releases.request_rollback(ctx.second, admin())

    assert_enqueued(
      worker: Workers.RollbackRelease,
      args: %{release_id: ctx.second.id, login: "tester"}
    )

    assert :ok =
             perform_job(Workers.RollbackRelease, %{release_id: ctx.second.id, login: "tester"})

    rolled_back = reload!(ctx.second)
    assert rolled_back.status == :rolled_back
    assert rolled_back.rolled_back_by_login == "tester"
  end
end
