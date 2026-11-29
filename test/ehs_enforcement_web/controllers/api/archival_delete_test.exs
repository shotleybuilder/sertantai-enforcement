defmodule EhsEnforcementWeb.Api.ArchivalDeleteTest do
  @moduledoc """
  The two admin delete endpoints with archival (session
  2026-11-29-admin-split-archival): a delete archives the row, and a delete of a
  parent with live children is refused with the response shape they had before.
  """
  use EhsEnforcementWeb.ConnCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement.{Agency, Case}

  describe "DELETE /api/duplicates" do
    test "archives the selected cases", %{conn: conn} do
      case_record = case_for(agency(), offender())

      body =
        conn
        |> delete("/api/duplicates", %{"type" => "cases", "ids" => [case_record.id]})
        |> json_response(200)

      assert body["success"] and body["deleted"] == 1
      assert read_archived(Case, case_record.id).archived_at
    end

    test "is refused while children exist", %{conn: conn} do
      case_record = case_for(agency(), offender())
      offence_for(%{case_id: case_record.id}, legislation())

      body =
        conn
        |> delete("/api/duplicates", %{"type" => "cases", "ids" => [case_record.id]})
        |> json_response(200)

      refute body["success"]
      assert body["failed"] == 1
      assert is_nil(read_archived(Case, case_record.id).archived_at)
    end
  end

  describe "DELETE /api/agencies/:id" do
    test "archives an agency with no cases or notices", %{conn: conn} do
      agency = agency(:ea)

      assert %{"success" => true} =
               conn |> delete("/api/agencies/#{agency.id}") |> json_response(200)

      assert read_archived(Agency, agency.id).archived_at
    end

    test "is refused while children exist", %{conn: conn} do
      agency = agency()
      case_for(agency, offender())

      body = conn |> delete("/api/agencies/#{agency.id}") |> json_response(500)

      refute body["success"]
      assert body["details"] =~ "live Case record(s) still reference it"
      assert is_nil(read_archived(Agency, agency.id).archived_at)
    end
  end
end
