defmodule EhsEnforcement.Admin.ObanActorTest do
  @moduledoc """
  Background work runs as a system actor (session
  2026-11-29-admin-split-policies, D2): AshOban's persister, and the plain
  backfill worker.
  """
  use EhsEnforcement.DataCase, async: false
  use Oban.Testing, repo: EhsEnforcement.Repo

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Admin.{Actor, ActorPersister}

  describe "ActorPersister" do
    test "is AshOban's configured persister" do
      assert Application.get_env(:ash_oban, :actor_persister) == ActorPersister
      assert AshOban.lookup_actor(nil) == {:ok, Actor.system("oban")}
    end

    test "a scheduled job (no stored actor) runs as system(\"oban\")" do
      assert ActorPersister.lookup(nil) == {:ok, Actor.system("oban")}
    end

    test "round-trips an admin and a system actor through JSON" do
      for actor <- [Actor.admin("octocat"), Actor.system("scrape:hse")] do
        stored = actor |> ActorPersister.store() |> Jason.encode!() |> Jason.decode!()
        assert ActorPersister.lookup(stored) == {:ok, actor}
      end
    end

    test "stores nothing for a non-admin actor" do
      assert ActorPersister.store(%{org_id: 1}) == nil
      assert ActorPersister.store(nil) == nil
    end
  end

  describe "BackfillBreachData" do
    test "reads its case as the system" do
      case_record = case_for(agency(), offender())

      {:ok, _} =
        Ash.update(case_record, %{offence_breaches: "s.2 HSWA 1974"},
          action: :update_from_scraping,
          actor: test_actor()
        )

      # :ok only if the authorised Ash.get found the case (a nil actor is refused)
      assert :ok =
               perform_job(EhsEnforcement.Scraping.Backfill.BackfillBreachData, %{
                 "case_id" => case_record.id
               })
    end
  end
end
