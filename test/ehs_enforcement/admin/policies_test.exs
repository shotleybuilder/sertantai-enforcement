defmodule EhsEnforcement.Admin.PoliciesTest do
  @moduledoc """
  The admin image's policies (session 2026-11-29-admin-split-policies): every
  in-scope resource accepts only an admin or system actor. Checked with
  `Ash.can?` on each resource's first read and first write action, and with a
  real read that requests authorisation without an actor.
  """
  use EhsEnforcement.DataCase, async: true

  alias EhsEnforcement.Admin.Actor

  @resources [
    EhsEnforcement.Enforcement.Case,
    EhsEnforcement.Enforcement.Notice,
    EhsEnforcement.Enforcement.Offender,
    EhsEnforcement.Enforcement.Offence,
    EhsEnforcement.Enforcement.Legislation,
    EhsEnforcement.Enforcement.Agency,
    EhsEnforcement.Enforcement.Metrics,
    EhsEnforcement.Enforcement.OffenderMatchReview,
    EhsEnforcement.Enforcement.Enrichment,
    EhsEnforcement.Enforcement.EnrichmentValidation,
    EhsEnforcement.Scraping.ScrapeSession,
    EhsEnforcement.Scraping.ProcessingLog,
    EhsEnforcement.Scraping.ScrapedCase,
    EhsEnforcement.Scraping.ScrapeRequest,
    EhsEnforcement.Configuration.ScrapingConfig,
    EhsEnforcement.Events.Event
  ]

  defp first_action(resource, types) do
    Enum.find(Ash.Resource.Info.actions(resource), &(&1.type in types))
  end

  test "the build is the admin role" do
    assert EhsEnforcement.Role.admin?()
  end

  # Event has no read action (AshEvents writes it); every other resource has both
  test "all 16 resources carry the policy authorizer" do
    for resource <- @resources do
      assert Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource), inspect(resource)
    end
  end

  for resource <- @resources do
    describe "#{inspect(resource)}" do
      @resource resource

      test "an admin or system actor may read and write" do
        read = first_action(@resource, [:read])
        write = first_action(@resource, [:create, :update, :destroy])

        for actor <- [Actor.admin("tester"), Actor.system("test")],
            action <- Enum.reject([read, write], &is_nil/1) do
          assert Ash.can?({@resource, action.name}, actor),
                 "#{inspect(actor)} #{action.name}"
        end
      end

      test "a hub-shaped, hand-built tenant or nil actor may not" do
        read = first_action(@resource, [:read])
        write = first_action(@resource, [:create, :update, :destroy])

        for actor <- [
              %{org_id: Ecto.UUID.generate(), role: :member},
              %Actor{login: "x", role: :tenant},
              nil
            ],
            action <- Enum.reject([read, write], &is_nil/1) do
          refute Ash.can?({@resource, action.name}, actor), "#{inspect(actor)} #{action.name}"
        end
      end
    end
  end

  test "a read that requests authorisation without an actor is forbidden" do
    for resource <- [EhsEnforcement.Enforcement.Case, EhsEnforcement.Scraping.ScrapeSession] do
      assert {:error, %Ash.Error.Forbidden{}} = Ash.read(resource, authorize?: true)
    end
  end
end
