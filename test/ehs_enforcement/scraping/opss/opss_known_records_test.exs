defmodule EhsEnforcement.Scraping.Opss.OpssKnownRecordsTest do
  @moduledoc """
  A re-scrape meets OPSS notices and cases it already holds (GlitchTip
  ENFORCEMENT-BACKEND-G and H, 2027-01-01). A known record is a duplicate, not
  an error, and it creates no offender.
  """
  use EhsEnforcement.DataCase

  require Ash.Query

  alias EhsEnforcement.Enforcement.{Agency, Case, Notice, Offender}
  alias EhsEnforcement.Scraping.Opss.OpssCaseProcessor
  alias EhsEnforcement.Scraping.Opss.OpssEnforcementScraper.ScrapedAction
  alias EhsEnforcement.Scraping.Opss.OpssNoticeProcessor

  setup do
    {:ok, _agency} =
      Ash.create(
        Agency,
        %{
          name: "Office for Product Safety and Standards",
          code: :opss,
          base_url:
            "https://www.gov.uk/government/organisations/office-for-product-safety-and-standards"
        },
        actor: test_actor()
      )

    :ok
  end

  describe "a known notice" do
    test "is a duplicate, and its offender isn't created again" do
      action = notice_action()

      # Stored under another offender, as when a name reads differently.
      {:ok, processed} = OpssNoticeProcessor.process_notice(action)

      {:ok, %Notice{}} =
        OpssNoticeProcessor.create_notice_from_processed(
          renamed(processed),
          test_actor()
        )

      offenders = count(Offender)

      assert {:ok, :duplicate} =
               OpssNoticeProcessor.process_and_create_notice(action, test_actor())

      assert count(Offender) == offenders
      assert count(Notice) == 1
    end

    test "an archived one is a duplicate, and stays archived" do
      action = notice_action()

      {:ok, %Notice{} = notice} =
        OpssNoticeProcessor.process_and_create_notice(action, test_actor())

      :ok = Ash.destroy(notice, actor: test_actor())

      assert {:ok, :duplicate} =
               OpssNoticeProcessor.process_and_create_notice(action, test_actor())

      assert count(Notice) == 0
    end

    test "the duplicate insert's own error is recognised (a run racing another)" do
      {:ok, processed} = OpssNoticeProcessor.process_notice(notice_action())

      {:ok, %Notice{} = notice} =
        OpssNoticeProcessor.create_notice_from_processed(processed, test_actor())

      {:error, %Ash.Error.Invalid{} = error} =
        Ash.create(
          Notice,
          %{
            regulator_id: notice.regulator_id,
            agency_id: notice.agency_id,
            offender_id: notice.offender_id
          },
          actor: test_actor()
        )

      assert OpssNoticeProcessor.duplicate_error?(error)
    end

    test "a new notice is still created" do
      assert {:ok, %Notice{}} =
               OpssNoticeProcessor.process_and_create_notice(notice_action(), test_actor())
    end
  end

  describe "a known case" do
    test "is a duplicate, and its offender isn't created again" do
      action = case_action()
      {:ok, processed} = OpssCaseProcessor.process_case(action)

      {:ok, %Case{}} =
        OpssCaseProcessor.create_case_from_processed(renamed(processed), test_actor())

      offenders = count(Offender)

      assert {:ok, :duplicate} = OpssCaseProcessor.process_and_create_case(action, test_actor())
      assert count(Offender) == offenders
      assert count(Case) == 1
    end

    test "an archived one is a duplicate, and stays archived" do
      action = case_action()
      {:ok, %Case{} = case} = OpssCaseProcessor.process_and_create_case(action, test_actor())
      :ok = Ash.destroy(case, actor: test_actor())

      assert {:ok, :duplicate} = OpssCaseProcessor.process_and_create_case(action, test_actor())
      assert count(Case) == 0
    end

    test "the duplicate insert's own error is recognised (a run racing another)" do
      {:ok, processed} = OpssCaseProcessor.process_case(case_action())

      {:ok, %Case{} = case} =
        OpssCaseProcessor.create_case_from_processed(processed, test_actor())

      {:error, %Ash.Error.Invalid{} = error} =
        Ash.create(
          Case,
          %{
            regulator_id: case.regulator_id,
            agency_id: case.agency_id,
            offender_id: case.offender_id
          },
          actor: test_actor()
        )

      assert OpssCaseProcessor.duplicate_error?(error)
    end

    test "a new case is still created" do
      assert {:ok, %Case{}} =
               OpssCaseProcessor.process_and_create_case(case_action(), test_actor())
    end
  end

  defp renamed(processed),
    do: %{processed | offender_attrs: %{processed.offender_attrs | name: "Renamed Trading Ltd"}}

  defp count(resource), do: resource |> Ash.read!(actor: test_actor()) |> length()

  defp notice_action do
    %ScrapedAction{
      business_name: "Test Business Ltd",
      action_type: "Recall Notice",
      action_date: ~D[2024-10-15],
      category: "Product Safety",
      products: "Electric scooter model X",
      breached_regulations: "General Product Safety Regulations 2005",
      detail: "Product failed safety testing",
      scrape_timestamp: DateTime.utc_now(),
      period: "opss-enforcement-actions-1-october-2024-to-31-march-2025"
    }
  end

  defp case_action do
    %ScrapedAction{
      business_name: "Dangerous Toys Ltd",
      action_type: "Prosecution",
      action_date: ~D[2024-06-15],
      category: "Product Safety",
      products: "Children's toys with excessive lead paint",
      breached_regulations: "General Product Safety Regulations 2005",
      detail: "Company sold toys exceeding lead limits",
      fine: 50_000,
      costs: 12_500,
      confiscation: nil,
      court: "Manchester Crown Court",
      imprisonment: nil,
      scrape_timestamp: DateTime.utc_now(),
      period: "opss-enforcement-actions-1-april-2024-to-30-september-2024"
    }
  end
end
