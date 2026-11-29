defmodule EhsEnforcement.Oban.ScheduledJobsTest do
  @moduledoc """
  The 12 scheduled jobs (session 2026-11-28-metrics-refresh-trigger, #22):
  cron-only AshOban scheduled actions on generic actions. Each runs once per
  tick, as `system("oban")`, instead of a per-record trigger that enqueued one
  crashing worker per row.
  """
  use EhsEnforcement.DataCase, async: false
  use Oban.Testing, repo: EhsEnforcement.Repo

  alias EhsEnforcement.Enforcement.{Case, Metrics, Notice}
  alias EhsEnforcement.Scraping.ScrapeSession

  @jobs [
    {Case, :scheduled_scrape_hse, "0 2 * * *", :scrape_hse_cases},
    {Case, :weekly_scrape_deep, "0 3 * * 0", :scrape_hse_cases_deep},
    {Case, :scheduled_scrape_ea, "0 4 * * 1", :scrape_ea_cases},
    {Case, :weekly_scrape_nrw, "0 5 * * 2", :scrape_nrw_cases},
    {Case, :monthly_scrape_caa, "0 6 15 * *", :scrape_caa_prosecutions},
    {Case, :monthly_scrape_opss, "0 6 1 * *", :scrape_opss_cases},
    {Case, :monthly_scrape_orr, "0 7 1 * *", :scrape_orr_prosecutions},
    {Case, :monthly_scrape_mca, "0 8 15 * *", :scrape_mca_prosecutions},
    {Notice, :monthly_scrape_sepa, "0 5 1 * *", :scrape_sepa_penalties},
    {Notice, :monthly_scrape_caa_undertakings, "0 7 15 * *", :scrape_caa_undertakings},
    {Notice, :weekly_scrape_fra, "0 6 * * 3", :scrape_fra_notices},
    {Metrics, :weekly_metrics_refresh, "0 4 * * 0", :scheduled_refresh}
  ]

  describe "the jobs are scheduled actions, not per-record triggers" do
    test "Case, Notice and Metrics have no triggers" do
      for resource <- [Case, Notice, Metrics] do
        assert AshOban.Info.oban_triggers(resource) == []
      end
    end

    test "each of the 12 keeps its cron and runs a generic action" do
      for {resource, name, cron, action} <- @jobs do
        schedule =
          resource
          |> AshOban.Info.oban_scheduled_actions()
          |> Enum.find(&(&1.name == name))

        assert schedule, "#{inspect(resource)} has no scheduled action #{name}"
        assert schedule.cron == cron
        assert schedule.action == action
        assert schedule.queue == if(resource == Metrics, do: :metrics, else: :scraping)
        assert Ash.Resource.Info.action(resource, action).type == :action
      end
    end

    test "the crontab has one worker entry per job and no schedulers" do
      config =
        AshOban.config(
          Application.fetch_env!(:ehs_enforcement, :ash_domains),
          queues: [default: 1, scraping: 1, metrics: 1, backfill: 1],
          plugins: [{Oban.Plugins.Cron, []}]
        )

      crontab = config |> Keyword.fetch!(:plugins) |> Keyword.fetch!(Oban.Plugins.Cron)
      crontab = Keyword.fetch!(crontab, :crontab)

      assert length(crontab) == 12

      for {_cron, module, _opts} <- crontab do
        refute module |> Module.split() |> Enum.member?("Scheduler")
      end

      assert Enum.sort(Enum.map(crontab, &elem(&1, 0))) ==
               Enum.sort(Enum.map(@jobs, &elem(&1, 2)))
    end
  end

  describe "the metrics job" do
    test "its worker runs the refresh as the system and returns :ok" do
      assert :ok =
               perform_job(
                 EhsEnforcement.Enforcement.Metrics.AshOban.Worker.WeeklyMetricsRefresh,
                 %{}
               )
    end

    test "the action reports the refresh as a result, not an error" do
      assert {:ok, %{periods_refreshed: n}} =
               Ash.run_action(
                 Ash.ActionInput.for_action(Metrics, :scheduled_refresh, %{}, actor: test_actor())
               )

      assert is_integer(n)
    end
  end

  describe "scrape sessions the scheduled scrapes create" do
    test "accept every agency they write, including :opss and :ea" do
      for agency <- [:ea, :opss] do
        assert {:ok, %ScrapeSession{agency: ^agency}} =
                 Ash.create(
                   ScrapeSession,
                   %{session_id: "sched-#{agency}", agency: agency, status: :running},
                   actor: test_actor()
                 )
      end
    end

    test "the EA agency module names its sessions :ea" do
      source = File.read!("lib/ehs_enforcement/scraping/agencies/ea.ex")
      refute source =~ "agency: :environment_agency"
    end
  end
end
