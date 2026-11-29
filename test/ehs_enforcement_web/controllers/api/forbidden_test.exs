defmodule EhsEnforcementWeb.Api.ForbiddenTest do
  @moduledoc """
  With no admin actor (the stand-in disabled, as in a prod admin image before
  step 8), the admin image's API refuses with a 403 (session
  2026-11-29-admin-split-policies).
  """
  use EhsEnforcementWeb.ConnCase, async: false

  import EhsEnforcement.ArchivalFixtures

  setup do
    login = Application.get_env(:ehs_enforcement, :admin_stand_in_login)
    on_exit(fn -> Application.put_env(:ehs_enforcement, :admin_stand_in_login, login) end)
    %{agency: agency()}
  end

  test "with the stand-in, the same requests succeed", %{conn: conn, agency: agency} do
    case_record = case_for(agency, offender())
    assert get(conn, "/api/cases/#{case_record.id}").status == 200
    assert patch(conn, "/api/agencies/#{agency.id}", %{"name" => agency.name}).status == 200
  end

  test "without it, a read and a write return 403", %{conn: conn, agency: agency} do
    case_record = case_for(agency, offender())
    Application.put_env(:ehs_enforcement, :admin_stand_in_login, nil)

    for conn <- [
          get(conn, "/api/cases/#{case_record.id}"),
          patch(conn, "/api/agencies/#{agency.id}", %{"name" => "Renamed"})
        ] do
      assert conn.status == 403
      assert json_response(conn, 403) == %{"success" => false, "error" => "forbidden"}
    end

    assert {:ok, %{name: name}} =
             Ash.get(EhsEnforcement.Enforcement.Agency, agency.id, actor: test_actor())

    assert name == agency.name
  end
end
