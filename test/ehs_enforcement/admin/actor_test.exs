defmodule EhsEnforcement.Admin.ActorTest do
  @moduledoc "The admin actor's constructors (session 2026-11-29-admin-split-policies)."
  use ExUnit.Case, async: true

  alias EhsEnforcement.Admin.Actor

  describe "admin/1" do
    test "builds an admin actor from a login" do
      assert %Actor{login: "octocat", role: :admin, source: nil} = Actor.admin("octocat")
    end

    test "refuses an empty or non-binary login" do
      assert_raise ArgumentError, fn -> Actor.admin("") end
      assert_raise ArgumentError, fn -> Actor.admin(nil) end
    end
  end

  describe "system/1" do
    test "builds a system actor named by its source" do
      assert %Actor{login: "system", role: :system, source: "oban"} = Actor.system("oban")
    end
  end

  describe "new/1" do
    test "builds the admin and system roles" do
      assert %Actor{role: :admin, login: "a"} = Actor.new(%{role: :admin, login: "a"})
      assert %Actor{role: :system, source: "s"} = Actor.new(%{role: :system, source: "s"})
    end

    test "refuses any other role" do
      assert_raise ArgumentError, fn -> Actor.new(%{role: :tenant, login: "x"}) end
      assert_raise ArgumentError, fn -> Actor.new(%{org_id: 1, role: :member}) end
    end
  end

  describe "opts/1" do
    test "gives no opts for nil, so authorisation isn't requested" do
      assert Actor.opts(nil) == []
    end

    test "passes any other actor on unchanged" do
      admin = Actor.admin("a")
      hub = %{org_id: 1, role: :member}
      assert Actor.opts(admin) == [actor: admin]
      assert Actor.opts(hub) == [actor: hub]
    end
  end

  describe "or_system/2 and put_default/2" do
    test "keep a given actor and default a missing one" do
      admin = Actor.admin("a")
      assert Actor.or_system(admin, "scrape:hse") == admin
      assert Actor.or_system(nil, "scrape:hse") == Actor.system("scrape:hse")
      assert Actor.put_default([actor: admin], "x")[:actor] == admin
      assert Actor.put_default([], "x")[:actor] == Actor.system("x")
    end
  end
end
