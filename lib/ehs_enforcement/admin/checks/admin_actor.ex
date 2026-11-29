defmodule EhsEnforcement.Admin.Checks.AdminActor do
  @moduledoc "Passes for an `EhsEnforcement.Admin.Actor` with role `:admin`."
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "the actor is an admin"

  @impl true
  def match?(%EhsEnforcement.Admin.Actor{role: :admin}, _context, _opts), do: true
  def match?(_actor, _context, _opts), do: false
end
