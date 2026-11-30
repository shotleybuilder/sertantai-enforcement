defmodule EhsEnforcementWeb.Api.SessionController do
  @moduledoc """
  `GET /api/session` (tenant image): the signed-in user's verified claims for
  the UI, per sertantai-auth's session contract. The SPA never reads the JWT;
  `Plugs.JwtAuth` has already verified it and put the fields in
  `:session_claims`.
  """
  use EhsEnforcementWeb, :controller

  def show(conn, _params) do
    json(conn, %{success: true, data: conn.assigns.session_claims})
  end
end
