defmodule EhsEnforcementWeb.Api.MatchReviewsControllerTest do
  @moduledoc """
  Match reviews record the acting admin's login (session
  2026-11-29-admin-split-policies): reviewed_by_login, from the stand-in actor.
  """
  use EhsEnforcementWeb.ConnCase, async: true

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement

  setup do
    offender = offender()

    {:ok, review} =
      Enforcement.create_review(
        %{
          offender_id: offender.id,
          confidence_score: 0.8,
          candidate_companies: [%{"company_number" => "01234567", "name" => "Archival Test Ltd"}]
        },
        actor: test_actor()
      )

    %{review: review}
  end

  test "approve records the admin's login", %{conn: conn, review: review} do
    conn =
      post(conn, "/api/match-reviews/#{review.id}/approve", %{"company_number" => "01234567"})

    assert %{"success" => true} = json_response(conn, 200)

    assert {:ok, %{status: :approved, reviewed_by_login: "test-admin"}} =
             Enforcement.get_review(review.id, actor: test_actor())

    # ...and gives the offender the chosen company number
    assert {:ok, %{company_registration_number: "01234567"}} =
             Ash.get(EhsEnforcement.Enforcement.Offender, review.offender_id, actor: test_actor())
  end

  test "skip records the admin's login", %{conn: conn, review: review} do
    assert %{"success" => true} =
             conn |> post("/api/match-reviews/#{review.id}/skip") |> json_response(200)

    assert {:ok, %{status: :skipped, reviewed_by_login: "test-admin"}} =
             Enforcement.get_review(review.id, actor: test_actor())
  end

  test "flag records the admin's login", %{conn: conn, review: review} do
    assert %{"success" => true} =
             conn |> post("/api/match-reviews/#{review.id}/flag") |> json_response(200)

    assert {:ok, %{status: :needs_review, reviewed_by_login: "test-admin"}} =
             Enforcement.get_review(review.id, actor: test_actor())
  end

  test "show gives the reviewer as a login only (step 4b)", %{conn: conn, review: review} do
    _ = post(conn, "/api/match-reviews/#{review.id}/skip")
    data = conn |> get("/api/match-reviews/#{review.id}") |> json_response(200) |> Map.get("data")

    assert data["reviewed_by_login"] == "test-admin"
    refute Map.has_key?(data, "reviewed_by")
    refute Map.has_key?(data, "reviewed_by_id")
  end
end
