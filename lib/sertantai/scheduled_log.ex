defmodule Sertantai.ScheduledLog do
  @moduledoc """
  One log line per scheduled (Oban cron) run, for stack's daily ops digest
  (stack `docs/standardisation/SCHEDULED_JOBS.md`, Jason 2026-12-12):

      [scheduled] job=<app>.<job> status=ok|skipped|failed duration_ms=<n> [note="<reason>"]

  Attach it once, in `Application.start/2`, before Oban starts:

      Sertantai.ScheduledLog.attach("hub")

  - Only cron jobs are logged (Oban Cron sets `meta["cron"]`).
  - `ok`: the job returned `:ok` (or `{:ok, _}`), even with nothing to do;
    `skipped`: `{:cancel, _}` or `{:snooze, _}`; `failed`: `{:error, _}`,
    a discard, or a raise. A failure with retries left adds
    `note="attempt n/m"`.
  - `failed` is logged at error level, the rest at info.
  - The job is `<app>.<the worker's last module segment, snake_case>`, or the
    worker's own `scheduled_name/0` (the audit purge: `audit_purge`).
  - The note never carries the error itself: no personal data, tenant names
    or secrets in the line.

  Fleet master: `sertantai-hub/devkit/jobs/scheduled_log.ex`. Each app keeps
  an identical copy at `lib/sertantai/scheduled_log.ex` (drift column JOBS).
  """

  require Logger

  @handler_id "sertantai-scheduled-log"
  @events [[:oban, :job, :stop], [:oban, :job, :exception]]

  @doc "Attaches the handler for `app` (the name's prefix). Safe to call twice."
  def attach(app) when is_binary(app) do
    case :telemetry.attach_many(@handler_id, @events, &__MODULE__.handle_event/4, %{app: app}) do
      :ok -> :ok
      {:error, :already_exists} -> :ok
    end
  end

  @doc "Detaches the handler."
  def detach, do: :telemetry.detach(@handler_id)

  @doc false
  def handle_event([:oban, :job, event], measurements, %{job: job} = meta, %{app: app}) do
    if cron?(job) do
      {status, note} = outcome(event, meta[:state], job)
      level = if status == "failed", do: :error, else: :info
      Logger.log(level, line(app, job, status, duration_ms(measurements), note))
    end

    :ok
  end

  def handle_event(_event, _measurements, _meta, _config), do: :ok

  @doc "The line, as logged."
  def line(app, job, status, duration_ms, note \\ nil) do
    base = "[scheduled] job=#{app}.#{name(job)} status=#{status} duration_ms=#{duration_ms}"
    if note, do: base <> ~s( note="#{note}"), else: base
  end

  defp cron?(%{meta: meta}) when is_map(meta), do: meta["cron"] == true or meta[:cron] == true
  defp cron?(_job), do: false

  defp outcome(:stop, :success, _job), do: {"ok", nil}
  defp outcome(:stop, state, _job) when state in [:cancelled, :snoozed], do: {"skipped", nil}
  defp outcome(_event, state, job), do: {"failed", retry_note(state, job)}

  defp retry_note(state, %{attempt: n, max_attempts: m})
       when state not in [:discard, :cancelled] and is_integer(n) and is_integer(m) and n < m,
       do: "attempt #{n}/#{m}"

  defp retry_note(_state, _job), do: nil

  defp duration_ms(%{duration: d}) when is_integer(d),
    do: System.convert_time_unit(d, :native, :millisecond)

  defp duration_ms(_measurements), do: 0

  defp name(%{worker: worker}) when is_binary(worker) do
    module = worker_module(worker)

    if module && function_exported?(module, :scheduled_name, 0) do
      module.scheduled_name()
    else
      worker |> String.split(".") |> List.last() |> Macro.underscore()
    end
  end

  defp name(_job), do: "unknown"

  defp worker_module(worker) do
    module = String.to_existing_atom("Elixir." <> worker)
    if Code.ensure_loaded?(module), do: module
  rescue
    ArgumentError -> nil
  end
end
