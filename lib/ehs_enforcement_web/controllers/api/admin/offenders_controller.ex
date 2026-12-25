defmodule EhsEnforcementWeb.Api.Admin.OffendersController do
  @moduledoc """
  Admin-image write actions split from `EhsEnforcementWeb.Api.OffendersController`
  (docs-dev/architecture/admin-production-split.md §4.2). Routed only when the
  image role is `:admin`; paths and response shapes are unchanged.
  """
  use EhsEnforcementWeb, :controller

  import EhsEnforcementWeb.Api.OffendersController, only: [serialize_offender: 1, totals: 0]
  alias EhsEnforcement.Enforcement.Offender

  @doc """
  Update an offender.

  PATCH /api/offenders/:id
  Body: %{...update fields...}
  """
  def update(conn, %{"id" => id} = params) do
    actor = Ash.PlugHelpers.get_actor(conn)

    with {:ok, offender_record} <- Ash.get(Offender, id, actor: actor),
         {:ok, updated_offender} <-
           Ash.update(offender_record, Map.drop(params, ["id"]), actor: actor),
         {:ok, updated_offender} <- Ash.load(updated_offender, totals(), actor: actor) do
      conn
      |> json(%{
        success: true,
        message: "Offender updated successfully",
        data: serialize_offender(updated_offender)
      })
    else
      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Offender not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          success: false,
          error: "Failed to update offender",
          details: inspect(reason)
        })
    end
  end
end
