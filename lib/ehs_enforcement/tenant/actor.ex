defmodule EhsEnforcement.Tenant.Actor do
  @moduledoc """
  The actor for a signed-in tenant user in the tenant image
  (admin-production-split.md step 7, #15). `EhsEnforcementWeb.Plugs.JwtAuth`
  builds it from a verified sertantai-auth session token.

  It may only read the published resources (`Admin.Checks.TenantRead`).
  Published data is the same for every account, so `org_id` and `role` are
  carried for logging and later use, not for row filtering.
  """

  @enforce_keys [:sub, :org_id, :role]
  defstruct [:sub, :org_id, :role]

  @type role :: :owner | :admin | :member
  @type t :: %__MODULE__{sub: String.t(), org_id: String.t(), role: role()}

  # Auth contract v3 (C9, K17): `viewer` is an app role only, so as a tenant
  # role it gets no access, like any other value.
  @roles %{"owner" => :owner, "admin" => :admin, "member" => :member}

  @doc """
  Builds the actor from a token's claims, already signature-checked. `sub` may
  be auth's `"user?id=<uuid>"` or a bare UUID; `org_id` must be a UUID; `role`
  one of auth's three tenant roles (contract v3). `org_kind` isn't read: published
  data is the same for every account (K46 `n.a.`).
  """
  @spec from_claims(map()) :: {:ok, t()} | {:error, atom()}
  def from_claims(claims) do
    with {:ok, sub} <- sub(claims["sub"]),
         {:ok, org_id} <- uuid(claims["org_id"], :invalid_org_id),
         {:ok, role} <- role(claims["role"]) do
      {:ok, %__MODULE__{sub: sub, org_id: org_id, role: role}}
    end
  end

  defp sub("user?id=" <> id), do: uuid(id, :invalid_sub)
  defp sub(id), do: uuid(id, :invalid_sub)

  defp uuid(value, error) when is_binary(value) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> {:ok, uuid}
      :error -> {:error, error}
    end
  end

  defp uuid(_value, error), do: {:error, error}

  defp role(role) when is_map_key(@roles, role), do: {:ok, Map.fetch!(@roles, role)}
  defp role(_role), do: {:error, :invalid_role}
end
