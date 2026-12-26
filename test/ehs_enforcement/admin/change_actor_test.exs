defmodule EhsEnforcement.Admin.ChangeActorTest do
  @moduledoc """
  A changeset built with no actor and run with `actor:` gives its changes the
  run-time actor (#29). Ash binds a change's `context` when the changeset is
  built, so a change that makes an Ash call or records a login reads the actor
  from its hook's changeset (`Actor.of/2`).
  """
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures
  import EhsEnforcement.ReleaseFixtures

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Configuration.ScrapingConfig
  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.{Case, Notice}
  alias EhsEnforcement.Enforcement.Releases.Release

  describe "Actor.of/2" do
    test "prefers the run-time actor in the changeset" do
      runtime = Actor.admin("runtime")
      changeset = %{context: %{private: %{actor: runtime}}}
      assert Actor.of(changeset, %{actor: Actor.system("build")}) == runtime
    end

    test "falls back to the change context's actor" do
      build = Actor.system("build")
      assert Actor.of(%{context: %{}}, %{actor: build}) == build
    end

    test "is nil when neither has one" do
      assert Actor.of(%{context: %{}}, %{actor: nil}) == nil
    end
  end

  describe "Case and Notice :create by agency_code" do
    setup do
      %{agency: agency()}
    end

    test "a Case built with no actor is created with the run-time one", %{agency: agency} do
      assert {:ok, record} =
               Case
               |> Ash.Changeset.for_create(:create, %{
                 agency_code: agency.code,
                 offender_attrs: %{name: "Runtime Actor Ltd"},
                 regulator_id: "ACT-C-1"
               })
               |> Ash.create(actor: test_actor())

      assert record.agency_id == agency.id
      assert record.offender_id
    end

    test "a Notice built with no actor is created with the run-time one", %{agency: agency} do
      assert {:ok, record} =
               Notice
               |> Ash.Changeset.for_create(:create, %{
                 agency_code: agency.code,
                 offender_attrs: %{name: "Runtime Notice Ltd"},
                 regulator_id: "ACT-N-1",
                 offence_action_type: :improvement_notice
               })
               |> Ash.create(actor: test_actor())

      assert record.agency_id == agency.id
      assert record.offender_id
    end
  end

  test "approving a match review records the run-time admin and updates the offender" do
    offender = offender("Review Actor Ltd")

    {:ok, review} =
      Enforcement.create_review(%{offender_id: offender.id, confidence_score: 0.8},
        actor: test_actor()
      )

    assert {:ok, approved} =
             review
             |> Ash.Changeset.for_update(:approve_match, %{selected_company_number: "01234567"})
             |> Ash.update(actor: admin())

    assert approved.reviewed_by_login == "tester"
    assert {:ok, updated} = Ash.get(Enforcement.Offender, offender.id, actor: test_actor())
    assert updated.company_registration_number == "01234567"
  end

  test "approving a held release records the run-time admin" do
    agency = agency()
    offender = offender()
    case_record = case_for(agency, offender)

    {:ok, _} =
      Enforcement.create_enrichment(
        %{case_id: case_record.id, layperson_summary: "A summary", model_version: "test"},
        actor: test_actor()
      )

    {:ok, release} = Enforcement.Releases.run_checks(draft!(), test_actor())
    assert release.status == :awaiting_approval

    assert {:ok, approved} =
             release
             |> Ash.Changeset.for_update(:approve, %{})
             |> Ash.update(actor: admin())

    assert %Release{status: :approved, approved_by_login: "tester"} = approved
  end

  test "merging offenders built with no actor archives the duplicates" do
    master = offender("Merge Master Ltd")
    duplicate = offender("Merge Duplicate Ltd")

    assert {:ok, _merged} =
             master
             |> Ash.Changeset.for_update(:sync_and_merge_duplicates, %{
               duplicate_ids: [duplicate.id]
             })
             |> Ash.update(actor: test_actor())

    assert {:error, _} = Ash.get(Enforcement.Offender, duplicate.id, actor: test_actor())
    assert read_archived(Enforcement.Offender, duplicate.id)
  end

  test "activating a scraping config built with no actor deactivates the others" do
    {:ok, first} =
      Ash.create(ScrapingConfig, %{name: "actor_first", is_active: true}, actor: admin())

    {:ok, second} =
      Ash.create(ScrapingConfig, %{name: "actor_second", is_active: false}, actor: admin())

    assert {:ok, activated} =
             second
             |> Ash.Changeset.for_update(:activate, %{})
             |> Ash.update(actor: admin())

    assert activated.is_active
    assert {:ok, first} = Ash.get(ScrapingConfig, first.id, actor: admin())
    refute first.is_active
  end
end
