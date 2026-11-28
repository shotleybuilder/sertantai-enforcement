defmodule EhsEnforcementWeb.Api.Admin.CasesController do
  @moduledoc """
  Admin-image write actions split from `EhsEnforcementWeb.Api.CasesController`
  (docs-dev/architecture/admin-production-split.md §4.2). Routed only when the
  image role is `:admin`; paths and response shapes are unchanged.
  """
  use EhsEnforcementWeb, :controller

  import EhsEnforcementWeb.Api.CasesController, only: [serialize_case: 1]
  alias EhsEnforcement.Enforcement.Case

  @doc """
  Update a case.

  PATCH /api/cases/:id
  Body: %{...update fields...}
  """
  def update(conn, %{"id" => id} = params) do
    current_user = conn.assigns[:current_user]

    with {:ok, case_record} <- Ash.get(Case, id, actor: current_user),
         {:ok, updated_case} <-
           Ash.update(case_record, Map.drop(params, ["id"]), actor: current_user) do
      conn
      |> json(%{
        success: true,
        message: "Case updated successfully",
        data: serialize_case(updated_case)
      })
    else
      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Case not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          success: false,
          error: "Failed to update case",
          details: inspect(reason)
        })
    end
  end
end
