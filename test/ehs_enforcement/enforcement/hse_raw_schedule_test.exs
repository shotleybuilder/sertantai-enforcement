defmodule EhsEnforcement.Enforcement.HseRawScheduleTest do
  # Puts :hse_raw_store in the app env, so not async
  use EhsEnforcement.DataCase, async: false

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Case
  alias EhsEnforcement.Enforcement.Case.AshOban.Worker, as: CaseWorker
  alias EhsEnforcement.HseRawStore

  @moduletag :capture_log

  defp crontab do
    config = EhsEnforcement.Application.oban_config()
    # One crontab, under the top-level :cron key (Oban 2.24), none in :plugins
    refute Enum.any?(config[:plugins] || [], &match?({Oban.Plugins.Cron, _}, &1))
    refute Enum.any?(config[:plugins] || [], &match?({Oban.Cron, _}, &1))

    Enum.map(config[:cron][:crontab], &{elem(&1, 0), elem(&1, 1)})
  end

  describe "the crontab" do
    test "loads the raw store hourly and leaves the live HSE scrapes out" do
      workers = Enum.map(crontab(), &elem(&1, 1))

      assert {"20 * * * *", CaseWorker.LoadHseRaw} in crontab()
      refute CaseWorker.ScheduledScrapeHse in workers
      refute CaseWorker.WeeklyScrapeDeep in workers
      # The rest stay on
      assert CaseWorker.ScheduledScrapeEa in workers
    end

    test "the switched-off schedules still exist on Case" do
      names = Case |> AshOban.Info.oban_scheduled_actions() |> Enum.map(& &1.name)

      assert :scheduled_scrape_hse in names
      assert :weekly_scrape_deep in names
      assert :load_hse_raw in names
    end

    test "emptying :schedules_off puts them back" do
      off = Application.get_env(:ehs_enforcement, :schedules_off)
      Application.put_env(:ehs_enforcement, :schedules_off, [])
      on_exit(fn -> Application.put_env(:ehs_enforcement, :schedules_off, off) end)

      workers = Enum.map(crontab(), &elem(&1, 1))
      assert CaseWorker.ScheduledScrapeHse in workers
      assert CaseWorker.WeeklyScrapeDeep in workers
    end
  end

  describe "the :load_hse_raw action" do
    setup do
      previous = Application.get_env(:ehs_enforcement, :hse_raw_store)
      on_exit(fn -> Application.put_env(:ehs_enforcement, :hse_raw_store, previous) end)
    end

    test "skips when no store is configured" do
      Application.put_env(:ehs_enforcement, :hse_raw_store, nil)

      assert {:ok, %{job: :hse_raw, skipped: :no_store}} =
               Case.load_hse_raw(%{}, actor: test_actor())
    end

    @tag :tmp_dir
    test "loads a batch from the configured store", %{tmp_dir: store} do
      {:ok, _} =
        Enforcement.create_agency(
          %{name: "Health and Safety Executive", code: :hse, base_url: "https://hse.gov.uk"},
          actor: test_actor()
        )

      HseRawStore.put_case(store)
      Application.put_env(:ehs_enforcement, :hse_raw_store, store)

      assert {:ok, %{job: :hse_raw, cases: 1, created: 1, errors: 0}} =
               Case.load_hse_raw(%{}, actor: test_actor())
    end
  end
end
