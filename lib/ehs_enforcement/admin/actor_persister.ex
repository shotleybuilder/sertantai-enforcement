defmodule EhsEnforcement.Admin.ActorPersister do
  @moduledoc """
  Stores an `EhsEnforcement.Admin.Actor` in an AshOban job's args and reads it
  back. Jobs that stored no actor (every scheduler-inserted trigger job) run as
  `Admin.Actor.system("oban")` (session 2026-11-29-admin-split-policies, D2).
  """
  use AshOban.ActorPersister

  alias EhsEnforcement.Admin.Actor

  @impl true
  def store(%Actor{login: login, role: role, source: source}),
    do: %{"login" => login, "role" => Atom.to_string(role), "source" => source}

  def store(_other), do: nil

  @impl true
  def lookup(nil), do: {:ok, Actor.system("oban")}
  def lookup(%{"role" => "admin", "login" => login}), do: {:ok, Actor.admin(login)}
  def lookup(%{"role" => "system", "source" => source}), do: {:ok, Actor.system(source)}
  def lookup(_other), do: {:ok, Actor.system("oban")}
end
