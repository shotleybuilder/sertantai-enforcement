defmodule EhsEnforcementWeb.PageController do
  @moduledoc """
  The admin site's bare paths. oauth2-proxy returns to `/` after GitHub sign-in,
  so `/` and `/home` send the browser on to the admin app (#45); the stock
  Phoenix page they used to render is gone. Admin image only.
  """
  use EhsEnforcementWeb, :controller

  @landing "/admin/releases"

  @doc "Redirects to the admin app's landing page."
  def home(conn, _params), do: redirect(conn, to: @landing)
end
