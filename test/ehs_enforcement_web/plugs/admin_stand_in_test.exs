defmodule EhsEnforcementWeb.Plugs.AdminStandInTest do
  @moduledoc "The dev and test stand-in for step 8's admin gate (session 2026-11-29-admin-split-policies)."
  use EhsEnforcementWeb.ConnCase, async: false

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcementWeb.Plugs.{AdminStandIn, RequireAdminActor}

  setup do
    login = Application.get_env(:ehs_enforcement, :admin_stand_in_login)
    on_exit(fn -> Application.put_env(:ehs_enforcement, :admin_stand_in_login, login) end)
  end

  test "sets the configured admin login as the actor", %{conn: conn} do
    conn = AdminStandIn.call(conn, AdminStandIn.init([]))
    assert Ash.PlugHelpers.get_actor(conn) == Actor.admin("test-admin")
  end

  test "sets nothing when the login is unset", %{conn: conn} do
    Application.put_env(:ehs_enforcement, :admin_stand_in_login, nil)
    conn = AdminStandIn.call(conn, AdminStandIn.init([]))
    assert Ash.PlugHelpers.get_actor(conn) == nil
  end

  describe "RequireAdminActor" do
    test "passes an admin actor", %{conn: conn} do
      conn =
        conn
        |> Ash.PlugHelpers.set_actor(Actor.admin("a"))
        |> RequireAdminActor.call(RequireAdminActor.init([]))

      refute conn.halted
    end

    test "refuses a system, hub-shaped or missing actor with a 403", %{conn: conn} do
      for actor <- [Actor.system("x"), %{org_id: 1, role: :member}, nil] do
        refused =
          conn
          |> Ash.PlugHelpers.set_actor(actor)
          |> RequireAdminActor.call(RequireAdminActor.init([]))

        assert refused.halted
        assert refused.status == 403
        assert Jason.decode!(refused.resp_body) == %{"success" => false, "error" => "forbidden"}
      end
    end
  end
end
