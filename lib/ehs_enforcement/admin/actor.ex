defmodule EhsEnforcement.Admin.Actor do
  @moduledoc """
  The actor every admin Ash call carries (admin-production-split.md §4.6).

  - `admin/1`: a person, by GitHub login. The dev and test stand-in builds it
    now (`EhsEnforcementWeb.Plugs.AdminStandIn`); step 8's `admin_gate.ex`
    builds it from the oauth2-proxy headers.
  - `system/1`: background work with no person behind it (Oban, scrapes,
    the metrics refresh, mix tasks), named by its `source`.

  Build it only through these constructors (or `new/1`, which refuses any
  other role). The policy checks match the role exactly, so a hand-built
  struct with another role is forbidden anyway.
  """

  @enforce_keys [:login, :role]
  defstruct [:login, :role, :source]

  @type role :: :admin | :system
  @type t :: %__MODULE__{login: String.t(), role: role(), source: String.t() | nil}

  @roles [:admin, :system]

  @doc "An admin, by GitHub login."
  @spec admin(String.t()) :: t()
  def admin(login) when is_binary(login) and byte_size(login) > 0,
    do: %__MODULE__{login: login, role: :admin}

  def admin(other),
    do: raise(ArgumentError, "admin login must be a non-empty string, got: #{inspect(other)}")

  @doc ~s(A system actor, named by the work it does: "oban", "scrape:hse" and so on.)
  @spec system(String.t()) :: t()
  def system(source) when is_binary(source) and byte_size(source) > 0,
    do: %__MODULE__{login: "system", role: :system, source: source}

  def system(other),
    do: raise(ArgumentError, "system source must be a non-empty string, got: #{inspect(other)}")

  @doc """
  The given actor, or a system actor for `source` when there is none: for
  entry points that may be called from a request (with its admin actor) or
  from background work (with none).
  """
  @spec or_system(t() | nil, String.t()) :: t()
  def or_system(nil, source), do: system(source)
  def or_system(%__MODULE__{} = actor, _source), do: actor

  @doc "Opts with `:actor` defaulted by `or_system/2`."
  @spec put_default(keyword(), String.t()) :: keyword()
  def put_default(opts, source),
    do: Keyword.put(opts, :actor, or_system(Keyword.get(opts, :actor), source))

  @doc """
  The actor a change's action runs with (#29). Ash binds a change's `context`
  when the changeset is built, so `context.actor` is nil if the caller built it
  with no actor and passed `actor:` only to `Ash.create`/`Ash.update`; the
  run-time actor is in `changeset.context.private.actor`.

  Call it from a hook (`before_action`/`after_action`) with the hook's own
  changeset: a change body runs at build time, before any run-time actor.
  """
  @spec of(map(), map()) :: term()
  def of(changeset, context) do
    get_in(changeset, [Access.key(:context, %{}), :private, :actor]) || Map.get(context, :actor)
  end

  @doc "Builds an actor from a map, refusing any role but `:admin` or `:system`."
  @spec new(%{required(:role) => role(), optional(atom()) => term()}) :: t()
  def new(%{role: :admin, login: login}), do: admin(login)
  def new(%{role: :system, source: source}), do: system(source)

  def new(attrs),
    do:
      raise(
        ArgumentError,
        "an admin actor's role must be one of #{inspect(@roles)}, got: #{inspect(attrs)}"
      )
end
