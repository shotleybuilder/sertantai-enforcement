defmodule EhsEnforcement.Admin.Checks.TenantRead do
  @moduledoc """
  Passes for a signed-in tenant's read in the tenant image: an
  `EhsEnforcement.Tenant.Actor` on a `:read` action
  (admin-production-split.md step 7, #15). A nil actor, any other actor, and
  any action that isn't a read are refused. It replaces step 4's
  `TenantPublicRead`, which let an anonymous read through.
  """
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "a signed-in tenant's read in the tenant image"

  @impl true
  def match?(%EhsEnforcement.Tenant.Actor{}, %{action: %{type: :read}}, _opts),
    do: EhsEnforcement.Role.tenant?()

  def match?(_actor, _context, _opts), do: false
end
