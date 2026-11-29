defmodule EhsEnforcement.Admin.TenantReadTest do
  @moduledoc """
  The tenant image's policies (session 2026-11-29-admin-split-policies, D3):
  anonymous reads of the 7 published resources only. Runs only in the tenant
  build (ENFORCEMENT_ROLE=tenant); see test/test_helper.exs.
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

  test "the 7 published resources read with no actor" do
    {:ok, _} =
      Ash.create(EhsEnforcement.Enforcement.Agency, %{code: :hse, name: "HSE"},
        actor: Actor.system("test")
      )

    for resource <- @published do
      assert {:ok, _rows} = Ash.read(resource), inspect(resource)
    end

    assert {:ok, [%{code: :hse}]} = Ash.read(EhsEnforcement.Enforcement.Agency)
  end

  test "a write with no actor is forbidden" do
    assert {:error, %Ash.Error.Forbidden{}} =
             Ash.create(EhsEnforcement.Enforcement.Agency, %{code: :ea, name: "EA"})
  end

  test "a read with a hub-shaped actor is forbidden (step 7 adds its rule)" do
    hub = %{org_id: Ecto.UUID.generate(), role: :member}
    refute Ash.can?({EhsEnforcement.Enforcement.Case, :read}, hub)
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
