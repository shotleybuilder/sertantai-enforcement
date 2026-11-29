defmodule EhsEnforcement.Admin.UnthreadedActorTest do
  @moduledoc """
  Deep calls get a real actor threaded down (step 4c): one with none is
  refused, and entry points with no person behind them default to a system
  actor. Session
  2026-11-29-admin-split-actor-sweep (before it, 2026-11-29-admin-split-policies,
  finding 12).
  """
  use EhsEnforcement.DataCase, async: true

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Configuration.ScrapingConfig

  setup do
    {:ok, config} =
      Ash.create(
        ScrapingConfig,
        %{name: "unthreaded-test", is_active: true, requests_per_minute: 7},
        actor: test_actor()
      )

    %{config: config}
  end

  test "get_active_config/1 with no actor is refused" do
    assert {:error, %Ash.Error.Forbidden{}} = ScrapingConfig.get_active_config([])
  end

  test "the rate limiter loads its config as the system (the failed dev scrape)" do
    assert %{requests_per_minute: 7} = EhsEnforcement.Scraping.RateLimiter.get_rate_limit_info()
  end

  test "an admin or system actor reads the config", %{config: config} do
    for actor <- [Actor.admin("tester"), Actor.system("test")] do
      assert {:ok, %ScrapingConfig{id: id}} = ScrapingConfig.get_active_config(actor: actor)
      assert id == config.id
    end
  end

  test "a hub-shaped actor is forbidden" do
    hub = %{org_id: Ecto.UUID.generate(), role: :member}

    assert {:error, %Ash.Error.Forbidden{}} =
             Ash.read(EhsEnforcement.Enforcement.Case, actor: hub)

    assert {:error, %Ash.Error.Forbidden{}} = ScrapingConfig.get_active_config(actor: hub)
  end
end
