defmodule EhsEnforcementWeb.Api.MatchReviewsController do
  use EhsEnforcementWeb, :controller

  alias EhsEnforcement.Enforcement

  @doc """
  List offender match reviews with optional filtering by status.

  GET /api/match-reviews?status=pending
  """
  def index(conn, params) do
    actor = Ash.PlugHelpers.get_actor(conn)
    status = params["status"]

    result =
      if status do
        # Convert string status to atom
        atom_status = String.to_existing_atom(status)
        Enforcement.reviews_by_status(atom_status, actor: actor)
      else
        # List all reviews (default to pending)
        Enforcement.pending_reviews(actor: actor)
      end

    case result do
      {:ok, reviews} ->
        conn
        |> json(%{
          success: true,
          data: serialize_reviews(reviews)
        })

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{
          success: false,
          error: "Failed to load reviews",
          details: inspect(reason)
        })
    end
  end

  @doc """
  Get a single match review by ID with full details.

  GET /api/match-reviews/:id
  """
  def show(conn, %{"id" => id}) do
    actor = Ash.PlugHelpers.get_actor(conn)

    case Enforcement.get_review(id, actor: actor, load: [:offender, :reviewed_by]) do
      {:ok, review} ->
        conn
        |> json(%{
          success: true,
          data: serialize_review_detail(review)
        })

      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Review not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{
          success: false,
          error: "Failed to load review",
          details: inspect(reason)
        })
    end
  end

  @doc """
  Approve a match review and update the offender with selected company number.

  POST /api/match-reviews/:id/approve
  Body: %{"company_number" => "12345678"}
  """
  def approve(conn, %{"id" => id, "company_number" => company_number}) do
    actor = Ash.PlugHelpers.get_actor(conn)

    with {:ok, review} <- Enforcement.get_review(id, actor: actor),
         {:ok, updated_review} <-
           Enforcement.approve_match(review, company_number, actor: actor, load: [:offender]) do
      conn
      |> json(%{
        success: true,
        message: "Match approved successfully",
        data: serialize_review_detail(updated_review)
      })
    else
      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Review not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          success: false,
          error: "Failed to approve match",
          details: inspect(reason)
        })
    end
  end

  @doc """
  Skip/reject a match review.

  POST /api/match-reviews/:id/skip
  """
  def skip(conn, %{"id" => id}) do
    actor = Ash.PlugHelpers.get_actor(conn)

    with {:ok, review} <- Enforcement.get_review(id, actor: actor),
         {:ok, updated_review} <-
           Enforcement.skip_match(review, actor: actor, load: [:offender]) do
      conn
      |> json(%{
        success: true,
        message: "Match skipped successfully",
        data: serialize_review_detail(updated_review)
      })
    else
      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Review not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          success: false,
          error: "Failed to skip match",
          details: inspect(reason)
        })
    end
  end

  @doc """
  Flag a match review for later review.

  POST /api/match-reviews/:id/flag
  Body: %{"notes" => "Need to verify company details"}
  """
  def flag(conn, %{"id" => id} = _params) do
    actor = Ash.PlugHelpers.get_actor(conn)

    with {:ok, review} <- Enforcement.get_review(id, actor: actor),
         {:ok, updated_review} <-
           Enforcement.flag_for_later(review, actor: actor, load: [:offender]) do
      conn
      |> json(%{
        success: true,
        message: "Review flagged for later",
        data: serialize_review_detail(updated_review)
      })
    else
      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Review not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          success: false,
          error: "Failed to flag review",
          details: inspect(reason)
        })
    end
  end

  # Private serialization functions

  defp serialize_reviews(reviews) do
    Enum.map(reviews, &serialize_review_summary/1)
  end

  defp serialize_review_summary(review) do
    %{
      id: review.id,
      offender_id: review.offender_id,
      offender_name: if(review.offender, do: review.offender.name, else: nil),
      status: review.status,
      confidence_score: review.confidence_score,
      candidate_count: length(review.candidate_companies || []),
      searched_at: review.searched_at,
      reviewed_at: review.reviewed_at,
      reviewed_by_id: review.reviewed_by_id,
      reviewed_by_login: review.reviewed_by_login
    }
  end

  defp serialize_review_detail(review) do
    %{
      id: review.id,
      offender_id: review.offender_id,
      offender: serialize_offender(review.offender),
      status: review.status,
      confidence_score: review.confidence_score,
      candidate_companies: review.candidate_companies || [],
      selected_company_number: review.selected_company_number,
      review_notes: review.review_notes,
      searched_at: review.searched_at,
      reviewed_at: review.reviewed_at,
      reviewed_by_id: review.reviewed_by_id,
      reviewed_by_login: review.reviewed_by_login,
      reviewed_by: serialize_reviewer(review),
      inserted_at: review.inserted_at,
      updated_at: review.updated_at
    }
  end

  defp serialize_offender(nil), do: nil

  defp serialize_offender(offender) do
    %{
      id: offender.id,
      name: offender.name,
      company_registration_number: offender.company_registration_number,
      town: offender.town,
      county: offender.county,
      postcode: offender.postcode
    }
  end

  # The reviewer as the frontend shows it ("by <email>"). New reviews carry the
  # admin's GitHub login (reviewed_by_login); reviews from before step 4a still
  # name a local user. Step 4b drops reviewed_by and shows the login.
  defp serialize_reviewer(%{reviewed_by_login: login}) when is_binary(login),
    do: %{id: nil, email: login}

  defp serialize_reviewer(%{reviewed_by: %{id: id, email: email}}), do: %{id: id, email: email}
  defp serialize_reviewer(_review), do: nil
end
