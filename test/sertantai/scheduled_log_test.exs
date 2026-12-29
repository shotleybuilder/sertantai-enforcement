defmodule Sertantai.ScheduledLogTest.Named do
  @moduledoc false
  def scheduled_name, do: "audit_purge"
end

defmodule Sertantai.ScheduledLogTest do
  # Fleet master test: sertantai-hub/devkit/jobs/test/scheduled_log_test.exs.
  # Calls the handler with metadata shaped as Oban 2.24 sends it.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Sertantai.ScheduledLog

  @config %{app: "app"}

  # The test config logs at :warning; let this module's info lines through.
  setup do
    Logger.put_module_level(ScheduledLog, :info)
    on_exit(fn -> Logger.delete_module_level(ScheduledLog) end)
  end

  defp job(attrs \\ %{}) do
    Map.merge(
      %{
        worker: "MyApp.Workers.DailyDigest",
        meta: %{"cron" => true},
        attempt: 1,
        max_attempts: 3
      },
      attrs
    )
  end

  defp emit(event, state, job, extra \\ %{}) do
    meta = Map.merge(%{job: job, state: state}, extra)
    duration = System.convert_time_unit(42, :millisecond, :native)

    capture_log(fn ->
      ScheduledLog.handle_event([:oban, :job, event], %{duration: duration}, meta, @config)
    end)
  end

  test "a successful run is ok, at info" do
    log = emit(:stop, :success, job())
    assert log =~ "[info]"
    assert log =~ "[scheduled] job=app.daily_digest status=ok duration_ms=42"
    refute log =~ "note="
  end

  test "a cancelled or snoozed run is skipped" do
    assert emit(:stop, :cancelled, job()) =~ "status=skipped"
    assert emit(:stop, :snoozed, job()) =~ "status=skipped"
  end

  test "a failure with retries left is failed, at error, with the attempt" do
    log =
      emit(:exception, :failure, job(%{attempt: 1}), %{kind: :error, reason: "a@b.c not sent"})

    assert log =~ "[error]"
    assert log =~ ~s(status=failed duration_ms=42 note="attempt 1/3")
    refute log =~ "a@b.c"
  end

  test "the last failure (discard) is failed with no note" do
    log = emit(:exception, :discard, job(%{attempt: 3}))
    assert log =~ "status=failed duration_ms=42"
    refute log =~ "note="
    assert emit(:stop, :discard, job()) =~ "status=failed"
  end

  test "a job that isn't cron is not logged" do
    assert emit(:stop, :success, job(%{meta: %{}})) == ""
    assert emit(:exception, :failure, job(%{meta: %{"cron" => false}})) == ""
  end

  test "a worker's scheduled_name/0 names the job" do
    log = emit(:stop, :success, job(%{worker: "Sertantai.ScheduledLogTest.Named"}))
    assert log =~ "job=app.audit_purge status=ok"
  end

  test "attach is safe to call twice" do
    # The app may have attached it at boot: leave that in place.
    ours = fn ->
      for %{id: "sertantai-scheduled-log"} = h <- :telemetry.list_handlers([:oban, :job]), do: h
    end

    if ours.() == [], do: on_exit(&ScheduledLog.detach/0)
    assert :ok = ScheduledLog.attach("app")
    assert :ok = ScheduledLog.attach("app")
    assert length(ours.()) == 2
  end
end
