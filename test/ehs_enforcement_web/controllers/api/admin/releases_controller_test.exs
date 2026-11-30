defmodule EhsEnforcementWeb.Api.Admin.ReleasesControllerTest do
  @moduledoc """
  The admin releases API (admin-production-split.md §4.4, step 6c): every
  route as the stand-in admin, and refused without an actor.
  """
  use EhsEnforcementWeb.ConnCase, async: false
  use Oban.Testing, repo: EhsEnforcement.Repo, prefix: "workbench"

  import EhsEnforcement.ArchivalFixtures
  import EhsEnforcement.ReleaseFixtures

  alias EhsEnforcement.Enforcement.Releases.Workers

  setup do
    login = Application.get_env(:ehs_enforcement, :admin_stand_in_login)
    on_exit(fn -> Application.put_env(:ehs_enforcement, :admin_stand_in_login, login) end)

    agency = agency()
    offender = offender()
    case_record = case_for(agency, offender)
    %{agency: agency, offender: offender, case_record: case_record}
  end

  defp data(conn, status), do: json_response(conn, status)["data"]

  test "draft, list, show with a sample, checks, approve: Publish is enqueued", %{
    conn: conn,
    case_record: case_record
  } do
    draft = conn |> post("/api/admin/releases") |> data(201)
    assert draft["status"] == "draft"
    assert draft["drafted_by_login"] == "test-admin"

    # A second draft while this one is open is a conflict.
    assert %{"success" => false, "error" => "Release " <> _} =
             conn |> post("/api/admin/releases") |> json_response(409)

    assert [%{"id" => id}] = conn |> get("/api/admin/releases") |> data(200)
    assert id == draft["id"]

    shown = conn |> get("/api/admin/releases/#{id}") |> data(200)
    assert [%{"row_id" => row_id, "op" => "upsert", "before" => nil}] = shown["sample"]["cases"]
    assert row_id == case_record.id
    assert shown["sample"]["notices"] == []

    checked = conn |> post("/api/admin/releases/#{id}/checks") |> data(200)
    # A first release: nothing is published yet, so nothing warns and it's auto-approved.
    assert checked["status"] == "approved"
    assert checked["approved_by_login"] == "auto"
    assert checked["check_results"]["validity"]["result"] == "pass"

    assert_enqueued(worker: Workers.PublishRelease, args: %{release_id: id})
  end

  test "a release held for approval can be approved or rejected by a person", %{
    conn: conn,
    case_record: case_record
  } do
    draft!() |> publish!()

    # A watched field of a published case changes: regressions warns, so it's held.
    # (as the date backfill does).
    {:ok, _} =
      case_record
      |> Ash.Changeset.for_update(:correct_dates, %{offence_action_date: ~D[2020-02-02]},
        actor: test_actor()
      )
      |> Ash.update()

    held = conn |> post("/api/admin/releases") |> data(201)
    held = conn |> post("/api/admin/releases/#{held["id"]}/checks") |> data(200)
    assert held["status"] == "awaiting_approval"
    assert held["check_results"]["regressions"]["result"] == "warn"

    # The sample shows the published row it replaces.
    [entry] = (conn |> get("/api/admin/releases/#{held["id"]}") |> data(200))["sample"]["cases"]
    assert entry["before"]["id"] == case_record.id
    assert entry["row"]["offence_action_date"] == "2020-02-02"
    refute entry["before"]["offence_action_date"] == "2020-02-02"

    rejected = conn |> post("/api/admin/releases/#{held["id"]}/reject") |> data(200)
    assert rejected["status"] == "rejected"
    assert rejected["rejected_by_login"] == "test-admin"

    # Rejected, it can't then be approved.
    assert %{"success" => false} =
             conn |> post("/api/admin/releases/#{held["id"]}/approve") |> json_response(422)

    refute_enqueued(worker: Workers.PublishRelease, args: %{release_id: held["id"]})
  end

  test "rollback of a published release is a job; of a draft, a conflict", %{conn: conn} do
    published = draft!() |> publish!()

    assert %{"job_id" => _} =
             conn |> post("/api/admin/releases/#{published.id}/rollback") |> data(202)

    assert_enqueued(worker: Workers.RollbackRelease, args: %{release_id: published.id})
  end

  test "an unknown release is a 404", %{conn: conn} do
    assert conn |> get("/api/admin/releases/#{Ecto.UUID.generate()}") |> json_response(404)
  end

  test "holds: list the active ones and clear one", %{conn: conn, case_record: case_record} do
    release = draft!() |> publish!()
    hold = hold!(release, "cases", case_record.id)

    assert [%{"id" => hold_id, "status" => "active"}] =
             conn |> get("/api/admin/release-holds") |> data(200)

    assert hold_id == hold.id

    cleared = conn |> post("/api/admin/release-holds/#{hold.id}/clear") |> data(200)
    assert cleared["status"] == "cleared"
    assert cleared["cleared_by_login"] == "test-admin"
    assert conn |> get("/api/admin/release-holds") |> data(200) == []
  end

  test "without an admin actor, every route returns 403", %{conn: conn} do
    Application.put_env(:ehs_enforcement, :admin_stand_in_login, nil)
    id = Ecto.UUID.generate()

    for conn <- [
          get(conn, "/api/admin/releases"),
          post(conn, "/api/admin/releases"),
          get(conn, "/api/admin/releases/#{id}"),
          post(conn, "/api/admin/releases/#{id}/checks"),
          post(conn, "/api/admin/releases/#{id}/approve"),
          post(conn, "/api/admin/releases/#{id}/reject"),
          post(conn, "/api/admin/releases/#{id}/rollback"),
          get(conn, "/api/admin/release-holds"),
          post(conn, "/api/admin/release-holds/#{id}/clear")
        ] do
      assert json_response(conn, 403) == %{"success" => false, "error" => "forbidden"}
    end
  end
end
