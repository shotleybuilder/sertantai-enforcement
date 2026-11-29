defmodule EhsEnforcement.Admin.Checks.TenantPublicRead do
  @moduledoc """
  Passes for an anonymous read in the tenant image: published data is public
  (admin-production-split.md §4.6; session 2026-11-29-admin-split-policies, D3).

  Only a nil actor passes. Step 7 adds the hub-JWT tenant actor and its own
  rule, so any other actor is refused here until then.
  """
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "an anonymous read in the tenant image"

  @impl true
  def match?(nil, %{action: %{type: :read}}, _opts), do: EhsEnforcement.Role.tenant?()
  def match?(_actor, _context, _opts), do: false
end
