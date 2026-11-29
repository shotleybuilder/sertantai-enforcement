defmodule EhsEnforcement.Admin.UnthreadedActorTest do
  @moduledoc """
  Deep code reached without an actor stays unauthorised in the admin image,
  as D5 (b) intends, and isn't refused as `actor: nil`. Step 4c threads real
  actors and flips to `:by_default`. Session 2026-11-29-admin-split-policies,
  finding 12.
  """
  use EhsEnforcement.DataCase, async: true

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Configuration.ScrapingConfig

  setup do
    {:ok, config} =
      Ash.create(
        ScrapingConfig,
        %{name: "unthreaded-test", is_active: true, requests_per_minute: 7},
        actor: Actor.system("test")
      )

    %{config: config}
  end

  test "get_active_config/1 with no actor reads the config", %{config: config} do
    assert {:ok, %ScrapingConfig{id: id}} = ScrapingConfig.get_active_config([])
    assert id == config.id
  end

  test "the rate limiter loads its config with no actor (the failed dev scrape)" do
    assert %{requests_per_minute: 7} = EhsEnforcement.Scraping.RateLimiter.get_rate_limit_info()
  end

  test "an admin or system actor still reads it" do
    for actor <- [Actor.admin("tester"), Actor.system("test")] do
      assert {:ok, %ScrapingConfig{}} = ScrapingConfig.get_active_config(actor: actor)
    end
  end

  test "a hub-shaped actor passed through Actor.opts/1 is still forbidden" do
    hub = %{org_id: Ecto.UUID.generate(), role: :member}

    assert {:error, %Ash.Error.Forbidden{}} =
             Ash.read(EhsEnforcement.Enforcement.Case, Actor.opts(hub))

    assert {:error, _forbidden} = ScrapingConfig.get_active_config(actor: hub)
  end
end
