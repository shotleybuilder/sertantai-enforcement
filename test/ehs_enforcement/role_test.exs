defmodule EhsEnforcement.RoleTest do
  @moduledoc """
  ENFORCEMENT_ROLE validation in config/config.exs
  (docs-dev/architecture/admin-production-split.md §4.1).
  """
  use ExUnit.Case, async: false

  @moduletag :tenant

  setup do
    saved = System.get_env("ENFORCEMENT_ROLE")

    on_exit(fn ->
      if saved,
        do: System.put_env("ENFORCEMENT_ROLE", saved),
        else: System.delete_env("ENFORCEMENT_ROLE")
    end)
  end

  defp role_for(value, env) do
    if value,
      do: System.put_env("ENFORCEMENT_ROLE", value),
      else: System.delete_env("ENFORCEMENT_ROLE")

    Config.Reader.read!("config/config.exs", env: env)[:ehs_enforcement][:role]
  end

  test "tenant and admin are accepted in any env" do
    assert role_for("tenant", :prod) == :tenant
    assert role_for("admin", :prod) == :admin
    assert role_for("tenant", :test) == :tenant
  end

  test "test and dev default to admin when unset" do
    assert role_for(nil, :test) == :admin
  end

  test "a prod build without a role fails closed" do
    assert_raise RuntimeError, ~r/must be set/, fn -> role_for(nil, :prod) end
  end

  test "an unknown or empty role is rejected" do
    assert_raise RuntimeError, ~r/got: "bogus"/, fn -> role_for("bogus", :test) end
    assert_raise RuntimeError, ~r/got: ""/, fn -> role_for("", :prod) end
  end
end
