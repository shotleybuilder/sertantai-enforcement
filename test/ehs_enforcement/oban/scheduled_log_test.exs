defmodule EhsEnforcement.Oban.ScheduledLogTest do
  @moduledoc """
  Enforcement's cron jobs write the fleet's line for stack's ops digest (#56,
  stack `docs/standardisation/SCHEDULED_JOBS.md`):

      [scheduled] job=enforcement.<name> status=ok|skipped|failed duration_ms=<n>

  `Sertantai.ScheduledLog` (a fleet copy) names a job after its worker's last
  module segment, so the AshOban `worker_module_name`s give the names the
  digest knows. Admin only: Oban runs in the admin image.
  """
  use EhsEnforcement.DataCase, async: false
  use Oban.Testing, repo: EhsEnforcement.Repo

  import ExUnit.CaptureLog

  alias EhsEnforcement.Enforcement.Case.AshOban.Worker.HseRaw
  alias EhsEnforcement.Enforcement.Metrics.AshOban.Worker.Metrics

  # The names stack's digest is told (jobs.conf). The first six it already
  # registers; never rename one once stack knows it.
  @names ~w(hse_raw ea nrw caa opss orr mca sepa caa_undertakings fra metrics)

  setup do
    # The test config logs at :warning; let the module's info lines through.
    Logger.put_module_level(Sertantai.ScheduledLog, :info)
    on_exit(fn -> Logger.delete_module_level(Sertantai.ScheduledLog) end)

    # The app attaches it in the admin image (Application.start/2).
    :ok = Sertantai.ScheduledLog.attach("enforcement")
    :ok
  end

  describe "a cron run" do
    test "a run that works logs status=ok" do
      log =
        capture_log([level: :info], fn ->
          assert :ok = perform_job(Metrics, %{}, meta: %{"cron" => true})
        end)

      assert log =~ ~r/\[scheduled\] job=enforcement\.metrics status=ok duration_ms=\d+/
    end

    @tag :tmp_dir
    test "a run that fails logs status=failed at error level", %{tmp_dir: store} do
      # An index the process can't open: RawLoader.run/3 returns {:error, _},
      # which the generic action's worker raises.
      index = Path.join(store, "index.jsonl")
      File.write!(index, "")
      File.chmod!(index, 0o000)
      on_exit(fn -> File.chmod(index, 0o644) end)

      previous = Application.get_env(:ehs_enforcement, :hse_raw_store)
      Application.put_env(:ehs_enforcement, :hse_raw_store, store)
      on_exit(fn -> Application.put_env(:ehs_enforcement, :hse_raw_store, previous) end)

      # perform_job re-raises the worker's exception, after Oban's telemetry.
      log =
        capture_log([level: :error], fn ->
          assert_raise Ash.Error.Unknown, fn ->
            perform_job(HseRaw, %{}, meta: %{"cron" => true})
          end
        end)

      assert log =~ ~r/\[error\].*\[scheduled\] job=enforcement\.hse_raw status=failed/s
    end

    test "a job that isn't cron logs nothing" do
      log =
        capture_log([level: :info], fn -> perform_job(Metrics, %{}) end)

      refute log =~ "[scheduled]"
    end
  end

  describe "the names" do
    test "every scheduled worker logs under the name stack is told, each once" do
      names =
        EhsEnforcement.Application.oban_config()[:cron][:crontab]
        |> Enum.map(fn entry -> elem(entry, 1) end)
        |> Enum.map(&logged_name/1)

      assert Enum.sort(names) == Enum.sort(@names)
      assert names == Enum.uniq(names)
    end
  end

  # The name exactly as the fleet module writes it, through its public line/5.
  defp logged_name(worker) do
    line = Sertantai.ScheduledLog.line("enforcement", %{worker: inspect(worker)}, "ok", 0)
    [_, name] = Regex.run(~r/job=enforcement\.(\S+) /, line)
    name
  end
end
