defmodule EhsEnforcement.Role do
  @moduledoc """
  The image role this build was compiled for: `:tenant` or `:admin`.

  Set at compile time from `ENFORCEMENT_ROLE` (see `config/config.exs` and
  `docs-dev/architecture/admin-production-split.md` §4.1). The tenant image serves
  read-only routes and starts no Oban; the admin image is the superset. Because the
  value comes from `Application.compile_env!/2`, a release refuses to boot if its
  runtime config disagrees with what it was compiled with.
  """

  @role Application.compile_env!(:ehs_enforcement, :role)

  @doc "The compiled role."
  @spec role() :: :tenant | :admin
  def role, do: @role

  @doc "True in the admin image."
  @spec admin?() :: boolean()
  def admin?, do: @role == :admin

  @doc "True in the tenant image."
  @spec tenant?() :: boolean()
  def tenant?, do: @role == :tenant
end
