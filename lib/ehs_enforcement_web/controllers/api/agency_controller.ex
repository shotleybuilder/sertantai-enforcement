defmodule EhsEnforcementWeb.Api.AgencyController do
  use EhsEnforcementWeb, :controller

  alias EhsEnforcement.Enforcement.Agency

  @doc """
  List all agencies via the API.
  """
  def index(conn, _params) do
    case Ash.read(Agency, actor: Ash.PlugHelpers.get_actor(conn)) do
      {:ok, agencies} ->
        conn
        |> json(%{
          success: true,
          data:
            Enum.map(agencies, fn agency ->
              %{
                id: agency.id,
                code: agency.code,
                name: agency.name,
                base_url: agency.base_url,
                enabled: agency.enabled,
                inserted_at: agency.inserted_at,
                updated_at: agency.updated_at
              }
            end)
        })

      {:error, error} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{
          success: false,
          error: "Failed to fetch agencies",
          details: Exception.message(error)
        })
    end
  end
end
