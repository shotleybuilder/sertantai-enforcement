defmodule EhsEnforcement.Scraping.Orr.OrrAiCaseProcessorOffenderAgenciesTest do
  @moduledoc """
  The processor never writes an offender's `agencies` itself: the case's
  `:create` adds the agency in its own transaction, so a case that fails
  leaves none behind (#34).
  """
  use EhsEnforcement.DataCase, async: false

  alias EhsEnforcement.Enforcement.{Agency, Offender}
  alias EhsEnforcement.Scraping.Orr.OrrAiCaseProcessor
  alias EhsEnforcement.Scraping.Orr.OrrAiPdfParser.ParsedCase

  setup do
    {:ok, agency} =
      Ash.create(
        Agency,
        %{code: :orr, name: "Office of Rail and Road", enabled: true},
        actor: test_actor()
      )

    %{agency: agency}
  end

  defp parsed(name, fine) do
    %ParsedCase{
      company_name: name,
      sentencing_date: ~D[2021-03-04],
      fine_amount: fine,
      year: 2021,
      legislation: []
    }
  end

  defp offender_named(name) do
    require Ash.Query

    Offender
    |> Ash.Query.filter(name == ^name)
    |> Ash.read_one!(actor: test_actor())
  end

  test "a case that fails leaves a new offender with no agency" do
    assert {:error, _} =
             OrrAiCaseProcessor.process_and_create_case(
               parsed("Failing Rail Ltd", "not a number"),
               test_actor()
             )

    assert offender_named("Failing Rail Ltd").agencies == []
  end

  test "a case that fails leaves a found offender's agencies as they were" do
    {:ok, _} = Ash.create(Offender, %{name: "Known Rail Ltd"}, actor: test_actor())

    assert {:error, _} =
             OrrAiCaseProcessor.process_and_create_case(
               parsed("Known Rail Ltd", "not a number"),
               test_actor()
             )

    assert offender_named("Known Rail Ltd").agencies == []
  end

  test "a saved case gives the offender its agency", %{agency: agency} do
    assert {:ok, _case} =
             OrrAiCaseProcessor.process_and_create_case(
               parsed("Good Rail Ltd", Decimal.new("1000")),
               test_actor()
             )

    assert offender_named("Good Rail Ltd").agencies == [agency.name]
  end
end
