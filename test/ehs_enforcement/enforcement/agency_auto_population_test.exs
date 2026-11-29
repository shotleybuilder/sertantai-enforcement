defmodule EhsEnforcement.Enforcement.AgencyAutoPopulationTest do
  @moduledoc """
  Creating a case or notice adds its agency's name to the offender's
  `agencies`, in the same transaction (session
  2026-11-29-offender-agencies-pool, #26). The old version spawned a process
  per record that read every case and notice, which ran the DB pool dry
  during scrapes.
  """
  use EhsEnforcement.DataCase

  alias EhsEnforcement.Enforcement

  describe "agency auto-population" do
    setup do
      {:ok, agency} =
        Enforcement.create_agency(
          %{
            name: "Health and Safety Executive",
            code: :hse,
            base_url: "https://www.hse.gov.uk",
            enabled: true
          },
          actor: test_actor()
        )

      {:ok, offender} =
        Enforcement.create_offender(
          %{
            name: "Test Auto Population Company",
            postcode: "AUTO123",
            industry: "Testing",
            business_type: :limited_company,
            agencies: []
          },
          actor: test_actor()
        )

      %{agency: agency, offender: offender}
    end

    test "creating a case adds its agency to the offender", %{
      agency: agency,
      offender: offender
    } do
      assert offender.agencies == []

      {:ok, _case} = create_case(agency, offender, "AUTO_TEST_001")

      assert agencies_of(offender) == [agency.name]
    end

    test "creating a notice adds its agency to the offender", %{
      agency: agency,
      offender: offender
    } do
      assert offender.agencies == []

      {:ok, _notice} = create_notice(agency, offender, "AUTO_NOTICE_001")

      assert agencies_of(offender) == [agency.name]
    end

    test "a case and a notice from the same agency don't duplicate it", %{
      agency: agency,
      offender: offender
    } do
      {:ok, _case} = create_case(agency, offender, "DUP_TEST_CASE")
      {:ok, _notice} = create_notice(agency, offender, "DUP_TEST_NOTICE")

      assert agencies_of(offender) == [agency.name]
    end

    test "two agencies are both kept, sorted", %{agency: hse, offender: offender} do
      {:ok, onr} =
        Enforcement.create_agency(
          %{name: "Office for Nuclear Regulation", code: :onr, enabled: true},
          actor: test_actor()
        )

      {:ok, _case1} = create_case(onr, offender, "MULTI_002")
      {:ok, _case2} = create_case(hse, offender, "MULTI_001")

      assert agencies_of(offender) == Enum.sort([hse.name, onr.name])
    end
  end

  test "Case and Notice don't spawn a process per record" do
    for path <- [
          "lib/ehs_enforcement/enforcement/resources/case.ex",
          "lib/ehs_enforcement/enforcement/resources/notice.ex"
        ] do
      source = File.read!(path)
      refute source =~ "spawn(", "#{path} spawns a process"
      refute source =~ "get_unique_agencies_for_offender", "#{path} scans every case and notice"
    end
  end

  defp create_case(agency, offender, regulator_id) do
    Enforcement.create_case(
      %{
        agency_id: agency.id,
        offender_id: offender.id,
        regulator_id: regulator_id,
        offence_result: "Guilty - Fine",
        offence_fine: Decimal.new("1000"),
        offence_action_date: Date.utc_today()
      },
      actor: test_actor()
    )
  end

  defp create_notice(agency, offender, regulator_id) do
    Enforcement.create_notice(
      %{
        agency_id: agency.id,
        offender_id: offender.id,
        regulator_id: regulator_id,
        notice_date: Date.utc_today(),
        offence_action_type: "Improvement Notice"
      },
      actor: test_actor()
    )
  end

  defp agencies_of(offender) do
    {:ok, offender} = Enforcement.get_offender(offender.id, actor: test_actor())
    offender.agencies
  end
end
