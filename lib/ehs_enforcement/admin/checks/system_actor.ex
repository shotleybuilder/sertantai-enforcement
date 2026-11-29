defmodule EhsEnforcement.Admin.Checks.SystemActor do
  @moduledoc "Passes for an `EhsEnforcement.Admin.Actor` with role `:system`."
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "the actor is the system"

  @impl true
  def match?(%EhsEnforcement.Admin.Actor{role: :system}, _context, _opts), do: true
  def match?(_actor, _context, _opts), do: false
end
