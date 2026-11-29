defmodule EhsEnforcementWeb.Plugs.AdminStandIn do
  @moduledoc """
  The dev and test stand-in for the admin gate (admin-production-split.md §4.6):
  it sets an `EhsEnforcement.Admin.Actor.admin/1` actor from the configured
  `:admin_stand_in_login`.

  The key is set only in `config/dev.exs` and `config/test.exs`. Unset (as in
  every prod build), the plug sets nothing, so every admin call is Forbidden
  until step 8 puts `admin_gate.ex` in its place. The router plugs it only in
  the admin image.
  """
  @behaviour Plug

  alias EhsEnforcement.Admin.Actor

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case Application.get_env(:ehs_enforcement, :admin_stand_in_login) do
      login when is_binary(login) and login != "" ->
        Ash.PlugHelpers.set_actor(conn, Actor.admin(login))

      _unset ->
        conn
    end
  end
end
