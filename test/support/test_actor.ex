defmodule EhsEnforcement.TestActor do
  @moduledoc """
  The actor tests pass to Ash calls. The admin image is `:by_default` since
  step 4c, so a call without an actor is refused (admin-production-split.md
  §4.6). Imported by `DataCase` and `ConnCase`. Tests of a person's path pass
  `Actor.admin("tester")` instead.
  """

  alias EhsEnforcement.Admin.Actor

  @doc "A system actor for test setup and calls: `actor: test_actor()`."
  @spec test_actor() :: Actor.t()
  def test_actor, do: Actor.system("test")
end
