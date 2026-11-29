defmodule EhsEnforcementWeb.Api.Admin.OffencesController do
  @moduledoc """
  Admin-image write actions split from `EhsEnforcementWeb.Api.OffencesController`
  (docs-dev/architecture/admin-production-split.md §4.2). Routed only when the
  image role is `:admin`; paths and response shapes are unchanged.
  """
  use EhsEnforcementWeb, :controller

  import EhsEnforcementWeb.Api.OffencesController, only: [serialize_offence: 1]
  alias EhsEnforcement.Enforcement.Offence

  @doc """
  Create a new offence.

  POST /api/offences
  Body: %{
    offence_description: "...",
    offence_reference: "...",
    legislation_part: "...",
    fine: 5000.00,
    sequence_number: 1,
    case_id: "uuid",
    notice_id: "uuid",
    legislation_id: "uuid"
  }
  """
  def create(conn, params) do
    actor = Ash.PlugHelpers.get_actor(conn)

    case Ash.create(Offence, params, actor: actor) do
      {:ok, offence_record} ->
        # Load relationships for response
        case Ash.load(offence_record, [:case, :notice, :legislation], actor: actor) do
          {:ok, loaded_offence} ->
            conn
            |> put_status(:created)
            |> json(%{
              success: true,
              message: "Offence created successfully",
              data: serialize_offence(loaded_offence)
            })

          {:error, _} ->
            # Fallback if load fails
            conn
            |> put_status(:created)
            |> json(%{
              success: true,
              message: "Offence created successfully",
              data: serialize_offence(offence_record)
            })
        end

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          success: false,
          error: "Failed to create offence",
          details: inspect(reason)
        })
    end
  end

  @doc """
  Update an offence.

  PATCH /api/offences/:id
  Body: %{...update fields...}
  """
  def update(conn, %{"id" => id} = params) do
    actor = Ash.PlugHelpers.get_actor(conn)

    with {:ok, offence_record} <- Ash.get(Offence, id, actor: actor),
         {:ok, updated_offence} <-
           Ash.update(offence_record, Map.drop(params, ["id"]), actor: actor),
         {:ok, loaded_offence} <-
           Ash.load(updated_offence, [:case, :notice, :legislation], actor: actor) do
      conn
      |> json(%{
        success: true,
        message: "Offence updated successfully",
        data: serialize_offence(loaded_offence)
      })
    else
      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Offence not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          success: false,
          error: "Failed to update offence",
          details: inspect(reason)
        })
    end
  end
end
