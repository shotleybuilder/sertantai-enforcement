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

  @doc """
  Ash opts carrying `actor`, or none when it is nil. Under the admin image's
  `:when_requested`, an explicit `actor: nil` requests authorisation and is
  refused, so code that may run without an actor threaded down to it passes
  this instead (session 2026-11-29-admin-split-policies, D5 b). Any other
  actor is passed on unchanged and its policies decide. Step 4c threads a real
  actor to every caller and flips to `:by_default`, where `[]` is refused too.
  """
  @spec opts(term()) :: keyword()
  def opts(nil), do: []
  def opts(actor), do: [actor: actor]

  @doc "Opts with `:actor` defaulted by `or_system/2`."
  @spec put_default(keyword(), String.t()) :: keyword()
  def put_default(opts, source),
    do: Keyword.put(opts, :actor, or_system(Keyword.get(opts, :actor), source))

  @doc "Builds an actor from a map, refusing any role but `:admin` or `:system`."
  @spec new(map()) :: t()
  def new(%{role: :admin, login: login}), do: admin(login)
  def new(%{role: :system, source: source}), do: system(source)

  def new(attrs),
    do:
      raise(
        ArgumentError,
        "an admin actor's role must be one of #{inspect(@roles)}, got: #{inspect(attrs)}"
      )
end
