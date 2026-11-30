defmodule EhsEnforcement.Enforcement.Releases.ApprovalTest do
  @moduledoc "Checks and approval of a release (admin-production-split.md §4.4, steps 2–3)."
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures
  import EhsEnforcement.ReleaseFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Checks, Release}

  setup do
    agency = agency()
    offender = offender()
    %{agency: agency, offender: offender, case_record: case_for(agency, offender)}
  end

  defp checked!(release) do
    {:ok, release} = Releases.run_checks(release, test_actor())
    release
  end

  # An unvalidated enrichment on the case: the AI check warns.
  defp warn!(ctx) do
    {:ok, _} =
      Enforcement.create_enrichment(
        %{case_id: ctx.case_record.id, layperson_summary: "A summary", model_version: "test"},
        actor: test_actor()
      )

    draft!() |> checked!()
  end

  test "all_pass_auto_approves" do
    release = draft!() |> checked!()

    assert release.status == :approved
    assert release.approved_by_login == "auto"
    assert release.approved_at
    assert release.check_set_version == Checks.version()
    assert Enum.all?(release.check_results, fn {_, %{"result" => r}} -> r == "pass" end)
  end

  test "block_check_stops_release", ctx do
    {:ok, _} =
      Enforcement.create_review(%{offender_id: ctx.offender.id, confidence_score: 0.8},
        actor: test_actor()
      )

    release = draft!() |> checked!()

    assert release.status == :checks_failed
    assert release.check_results["review_queues"]["result"] == "block"
    refute release.approved_by_login

    # A stopped release can't be approved, and is no longer open.
    assert {:error, _} = Releases.approve(release, admin())
    assert {:ok, _next} = Releases.draft(test_actor())
  end

  test "warn_check_holds_for_human", ctx do
    release = warn!(ctx)

    assert release.status == :awaiting_approval
    assert release.check_results["ai"]["result"] == "warn"
    refute release.approved_by_login

    # Only a person approves: a system actor is refused.
    assert {:error, %Ash.Error.Forbidden{}} = Releases.approve(release, test_actor())

    {:ok, approved} = Releases.approve(release, admin())

    assert approved.status == :approved
    assert approved.approved_by_login == "tester"
  end

  test "a person can reject a held release", ctx do
    {:ok, rejected} = ctx |> warn!() |> Releases.reject(admin())

    assert rejected.status == :rejected
    assert rejected.rejected_by_login == "tester"
  end

  test "rehash_mismatch_refuses_approval", ctx do
    release = warn!(ctx)

    # Tamper with a frozen row after the checks ran.
    Repo.query!(
      """
      UPDATE release_items SET row = jsonb_set(row, '{offence_result}', '"tampered"')
      WHERE release_id = $1 AND source_table = 'cases'
      """,
      [Ecto.UUID.dump!(release.id)]
    )

    assert {:error, %Ash.Error.Invalid{} = error} = Releases.approve(release, admin())
    assert Exception.message(error) =~ "no longer match"
    assert reload!(release).status == :awaiting_approval
  end

  test "auto-approval also refuses a batch that no longer matches its hash" do
    release = draft!()

    Repo.query!(
      "UPDATE release_items SET sha256 = 'x' WHERE release_id = $1 AND source_table = 'agencies'",
      [Ecto.UUID.dump!(release.id)]
    )

    release = checked!(release)

    assert release.status == :checks_failed
    assert release.check_results["hash"]["result"] == "block"
  end

  test "checks run only on a draft" do
    release = draft!() |> checked!()
    assert {:error, _} = Releases.run_checks(release, test_actor())
  end

  describe "policies" do
    @describetag :tenant

    test "no actor can read or create a release" do
      assert {:error, %Ash.Error.Forbidden{}} = Ash.read(Release)

      assert {:error, %Ash.Error.Forbidden{}} =
               Release |> Ash.Changeset.for_create(:open_draft, %{}) |> Ash.create()
    end
  end

  describe "admin and system actors" do
    test "may read releases" do
      draft!()

      assert {:ok, [_]} = Ash.read(Release, actor: admin())
      assert {:ok, [_]} = Ash.read(Release, actor: test_actor())
    end
  end
end
