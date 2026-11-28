defmodule EhsEnforcementWeb.Api.Admin.NoticesController do
  @moduledoc """
  Admin-image write actions split from `EhsEnforcementWeb.Api.NoticesController`
  (docs-dev/architecture/admin-production-split.md §4.2). Routed only when the
  image role is `:admin`; paths and response shapes are unchanged.
  """
  use EhsEnforcementWeb, :controller

  import EhsEnforcementWeb.Api.NoticesController, only: [serialize_notice: 1]
  alias EhsEnforcement.Enforcement.Notice

  @doc """
  Update a notice.

  PATCH /api/notices/:id
  Body: %{...update fields...}
  """
  def update(conn, %{"id" => id} = params) do
    current_user = conn.assigns[:current_user]

    with {:ok, notice_record} <- Ash.get(Notice, id, actor: current_user),
         {:ok, updated_notice} <-
           Ash.update(notice_record, Map.drop(params, ["id"]), actor: current_user) do
      conn
      |> json(%{
        success: true,
        message: "Notice updated successfully",
        data: serialize_notice(updated_notice)
      })
    else
      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Notice not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          success: false,
          error: "Failed to update notice",
          details: inspect(reason)
        })
    end
  end
end
