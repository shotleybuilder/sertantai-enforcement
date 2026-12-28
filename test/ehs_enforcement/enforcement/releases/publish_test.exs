defmodule EhsEnforcement.Enforcement.Releases.PublishTest do
  @moduledoc "Publish (admin-production-split.md §4.4, step 4)."
  use EhsEnforcement.DataCase, async: false
  use Oban.Testing, repo: EhsEnforcement.Repo, prefix: "workbench"

  import EhsEnforcement.ArchivalFixtures
  import EhsEnforcement.ReleaseFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Frozen, Release, ReleaseHold, Workers}

  setup do
    agency = agency()
    offender = offender()
    case_record = case_for(agency, offender)
    %{agency: agency, offender: offender, case_record: case_record}
  end

  defp approved!(release) do
    {:ok, release} = Releases.run_checks(release, test_actor())

    case release.status do
      :approved -> release
      :awaiting_approval -> elem(Releases.approve(release, admin()), 1)
    end
  end

  defp sql!(query, params), do: Repo.query!(query, params)

  # Rewrites an item's frozen row and fixes its hash and the release's, so the
  # batch still verifies: a valid-looking batch that Publish can't apply.
  defp rewrite_item!(release, table, row_id, fun) do
    item = item_for(release, table, row_id)
    row = fun.(item.row)

    sql!("UPDATE release_items SET row = $1, sha256 = $2 WHERE id = $3", [
      row,
      Frozen.hash(row),
      Ecto.UUID.dump!(item.id)
    ])

    sql!("UPDATE releases SET items_hash = $1 WHERE id = $2", [
      Frozen.items_hash(items!(release)),
      Ecto.UUID.dump!(release.id)
    ])
  end

  describe "a first release" do
    test "copies every row into public exactly, and is published", ctx do
      release = draft!() |> approved!()
      {:ok, published} = Releases.publish(release, test_actor())

      assert published.status == :published
      assert published.published_at

      for {resource, record} <- [
            {Enforcement.Agency, ctx.agency},
            {Enforcement.Offender, ctx.offender},
            {Enforcement.Case, ctx.case_record}
          ] do
        workbench = Ash.get!(resource, record.id, actor: test_actor())
        assert Frozen.freeze(published(resource, record.id)) == Frozen.freeze(workbench)
      end

      # Nothing was published before, so no item has a before-image.
      assert Enum.all?(items!(release), &is_nil(&1.before_image))
    end
  end

  test "publish_is_one_transaction", ctx do
    first = draft!() |> publish!()
    old_address = published(Enforcement.Offender, ctx.offender.id).address

    {:ok, _} =
      Enforcement.update_offender(ctx.offender, %{address: "9 Changed Lane"}, actor: test_actor())

    {:ok, _} =
      Enforcement.update_case_from_scraping(ctx.case_record, %{offence_result: "Changed"},
        actor: test_actor()
      )

    second = draft!() |> approved!()

    # The case now points at an agency that doesn't exist: the FK fails after
    # the offender's upsert has run.
    rewrite_item!(
      second,
      "cases",
      ctx.case_record.id,
      &Map.put(&1, "agency_id", Ecto.UUID.generate())
    )

    assert {:error, _reason} = Releases.publish(reload!(second), test_actor())

    failed = reload!(second)
    assert failed.status == :failed
    assert failed.error =~ "cases"

    # Nothing of it stuck: public, the before-images, the holds, the metrics.
    assert published(Enforcement.Offender, ctx.offender.id).address == old_address
    assert Enum.all?(items!(second), &is_nil(&1.before_image))
    assert reload!(first).status == :published

    # A failed release is closed: the next draft carries the same rows again.
    third = draft!()
    assert item_for(third, "offenders", ctx.offender.id)
  end

  test "publish_recomputes_metrics", ctx do
    assert published_count(Enforcement.Metrics) == 0

    draft!() |> publish!()

    # Tier 1: 3 periods for all agencies; tier 2: 3 periods per agency.
    assert published_count(Enforcement.Metrics) == 3 + 3

    # The workbench metrics are the admin dashboard's, refreshed by its own job.
    assert Ash.count!(Enforcement.Metrics, actor: test_actor()) == 0

    published_cases =
      Releases.Published.with_published(fn ->
        Enforcement.Metrics
        |> Ash.Query.filter(period == :year and is_nil(agency_id))
        |> Ash.read_one!(actor: test_actor())
      end)

    assert published_cases
    assert ctx.case_record

    # The published row carries the all-time agency figures the tenant
    # dashboard reads (session 2026-12-28-tenant-dashboard-agencies).
    stat =
      Map.get(published_cases.agency_stats, ctx.agency.id) ||
        Map.get(published_cases.agency_stats, to_string(ctx.agency.id))

    assert (stat["all_case_count"] || stat[:all_case_count]) == 1

    assert to_string(stat["latest_case_date"] || stat[:latest_case_date]) ==
             to_string(ctx.case_record.offence_action_date)
  end

  test "really deletes a tombstone from public, and stores its before-image", ctx do
    cases!(ctx.agency, ctx.offender, 30)
    draft!() |> publish!()

    archive!(ctx.case_record)
    release = draft!() |> approved!()
    {:ok, _} = Releases.publish(release, test_actor())

    refute published(Enforcement.Case, ctx.case_record.id)
    assert item_for(release, "cases", ctx.case_record.id).before_image["id"] == ctx.case_record.id
  end

  test "store_before_image changes only the before-image, never the frozen row", ctx do
    release = draft!()
    item = item_for(release, "cases", ctx.case_record.id)

    %Ash.BulkResult{status: :success} =
      Ash.bulk_create(
        [
          %{
            release_id: release.id,
            source_table: "cases",
            row_id: item.row_id,
            op: :upsert,
            row: Map.put(item.row, "regulator_id", "TAMPERED"),
            sha256: "0",
            before_image: %{"id" => item.row_id}
          }
        ],
        Releases.ReleaseItem,
        :store_before_image,
        actor: test_actor()
      )

    stored = item_for(release, "cases", ctx.case_record.id)
    assert stored.before_image == %{"id" => item.row_id}
    assert stored.row == item.row and stored.sha256 == item.sha256
    assert length(items!(release)) == length(items!(reload!(release)))
    assert :ok = Releases.verify_hash(release, test_actor())
  end

  test "marks a cleared hold's row released when it's published", ctx do
    first = draft!() |> publish!()

    {:ok, hold} =
      hold!(first, "cases", ctx.case_record.id)
      |> Ash.Changeset.for_update(:clear, %{}, actor: admin())
      |> Ash.update()

    second = draft!() |> publish!()

    assert Ash.get!(ReleaseHold, hold.id, actor: test_actor()).released_in_id == second.id
    assert Releases.draft(test_actor()) == {:error, :nothing_to_release}
  end

  test "refuses a batch that changed after approval", ctx do
    release = draft!() |> approved!()

    sql!("UPDATE release_items SET sha256 = 'x' WHERE release_id = $1 AND row_id = $2", [
      Ecto.UUID.dump!(release.id),
      Ecto.UUID.dump!(ctx.case_record.id)
    ])

    assert {:error, reason} = Releases.publish(release, test_actor())
    assert reason =~ "no longer match"
    assert reload!(release).status == :failed
    refute published(Enforcement.Case, ctx.case_record.id)
  end

  describe "the lifecycle" do
    test ":transition is gone, and steps out of order are refused" do
      refute Ash.Resource.Info.action(Release, :transition)

      release = draft!()

      for action <- [:start_publishing, :mark_published, :mark_failed, :mark_rolled_back] do
        assert {:error, %Ash.Error.Invalid{}} =
                 release
                 |> Ash.Changeset.for_update(action, %{}, actor: admin())
                 |> Ash.update(),
               "#{action} ran on a draft"
      end

      assert {:error, _} = Releases.publish(release, test_actor())
    end

    test "record_checks can't set a status outside the checks' outcomes" do
      {:ok, checking} =
        draft!()
        |> Ash.Changeset.for_update(:start_checks, %{}, actor: test_actor())
        |> Ash.update()

      assert {:error, %Ash.Error.Invalid{}} =
               checking
               |> Ash.Changeset.for_update(:record_checks, %{status: :published},
                 actor: test_actor()
               )
               |> Ash.update()
    end

    test "the database allows one open release" do
      draft!()

      assert {:error, _} =
               Release
               |> Ash.Changeset.for_create(:open_draft, %{}, actor: test_actor())
               |> Ash.create()
    end
  end

  describe "the PublishRelease job" do
    test "automatic approval enqueues it, and it publishes" do
      {:ok, approved} = draft!() |> Releases.run_checks(test_actor())

      assert_enqueued(worker: Workers.PublishRelease, args: %{release_id: approved.id})

      assert :ok = perform_job(Workers.PublishRelease, %{release_id: approved.id})
      assert reload!(approved).status == :published
    end

    test "a person's approval enqueues it", ctx do
      {:ok, _} =
        Enforcement.create_enrichment(
          %{case_id: ctx.case_record.id, layperson_summary: "A summary", model_version: "test"},
          actor: test_actor()
        )

      {:ok, held} = draft!() |> Releases.run_checks(test_actor())
      refute_enqueued(worker: Workers.PublishRelease)

      {:ok, approved} = Releases.approve(held, admin())
      assert_enqueued(worker: Workers.PublishRelease, args: %{release_id: approved.id})
    end

    test "a release that isn't approved isn't enqueued", ctx do
      {:ok, _} =
        Enforcement.create_review(%{offender_id: ctx.offender.id, confidence_score: 0.8},
          actor: test_actor()
        )

      {:ok, %{status: :checks_failed}} = draft!() |> Releases.run_checks(test_actor())
      refute_enqueued(worker: Workers.PublishRelease)
    end
  end
end
