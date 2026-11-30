defmodule EhsEnforcement.Admin.TenantReadTest do
  @moduledoc """
  The tenant image's policies: a signed-in tenant (`Tenant.Actor`) reads the 7
  published resources, and nothing else (step 7, #15; pass rule 5). No anonymous
  read since step 7. Runs only in the tenant build (ENFORCEMENT_ROLE=tenant);
  see test/test_helper.exs.
  """
  use EhsEnforcement.DataCase, async: true

  alias EhsEnforcement.Admin.Actor

  @moduletag :tenant_only

  @published [
    EhsEnforcement.Enforcement.Case,
    EhsEnforcement.Enforcement.Notice,
    EhsEnforcement.Enforcement.Offender,
    EhsEnforcement.Enforcement.Offence,
    EhsEnforcement.Enforcement.Legislation,
    EhsEnforcement.Enforcement.Agency,
    EhsEnforcement.Enforcement.Metrics
  ]

  test "the build is the tenant role, with authorisation by default" do
    assert EhsEnforcement.Role.tenant?()
    assert Ash.Domain.Info.authorize(EhsEnforcement.Enforcement) == :by_default
  end

  defp tenant do
    {:ok, actor} =
      EhsEnforcement.Tenant.Actor.from_claims(%{
        "sub" => "user?id=" <> Ecto.UUID.generate(),
        "org_id" => Ecto.UUID.generate(),
        "role" => "viewer"
      })

    actor
  end

  test "a signed-in tenant reads the 7 published resources" do
    {:ok, _} =
      Ash.create(EhsEnforcement.Enforcement.Agency, %{code: :hse, name: "HSE"},
        actor: Actor.system("test")
      )

    for resource <- @published do
      assert {:ok, _rows} = Ash.read(resource, actor: tenant()), inspect(resource)
    end

    assert {:ok, [%{code: :hse}]} = Ash.read(EhsEnforcement.Enforcement.Agency, actor: tenant())
  end

  test "a read with no actor is forbidden (no anonymous read since step 7)" do
    for resource <- @published do
      assert {:error, %Ash.Error.Forbidden{}} = Ash.read(resource), inspect(resource)
    end
  end

  test "a signed-in tenant can't create, update or destroy" do
    {:ok, agency} =
      Ash.create(EhsEnforcement.Enforcement.Agency, %{code: :hse, name: "HSE"},
        actor: Actor.system("test")
      )

    assert {:error, %Ash.Error.Forbidden{}} =
             Ash.create(EhsEnforcement.Enforcement.Agency, %{code: :ea, name: "EA"},
               actor: tenant()
             )

    assert {:error, %Ash.Error.Forbidden{}} =
             Ash.update(agency, %{name: "Changed"}, actor: tenant())

    assert {:error, %Ash.Error.Forbidden{}} = Ash.destroy(agency, actor: tenant())
    refute Ash.can?({EhsEnforcement.Enforcement.Case, :create}, tenant())
  end

  test "a write with no actor is forbidden" do
    assert {:error, %Ash.Error.Forbidden{}} =
             Ash.create(EhsEnforcement.Enforcement.Agency, %{code: :ea, name: "EA"})
  end

  test "a hand-built map with tenant fields is not a tenant actor" do
    hub = %{sub: Ecto.UUID.generate(), org_id: Ecto.UUID.generate(), role: :member}
    refute Ash.can?({EhsEnforcement.Enforcement.Case, :read}, hub)
  end

  test "admin-only resources don't read for a signed-in tenant" do
    for resource <- [
          EhsEnforcement.Enforcement.OffenderMatchReview,
          EhsEnforcement.Scraping.ScrapeSession
        ] do
      assert {:error, %Ash.Error.Forbidden{}} = Ash.read(resource, actor: tenant()),
             inspect(resource)
    end
  end

  test "admin-only resources don't read with no actor" do
    for resource <- [
          EhsEnforcement.Enforcement.OffenderMatchReview,
          EhsEnforcement.Scraping.ScrapeSession
        ] do
      assert {:error, %Ash.Error.Forbidden{}} = Ash.read(resource), inspect(resource)
    end
  end
end
