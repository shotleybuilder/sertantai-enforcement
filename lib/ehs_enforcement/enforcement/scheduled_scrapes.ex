defmodule EhsEnforcement.Enforcement.ScheduledScrapes do
  @moduledoc """
  The bodies of the scheduled jobs: Case's, Notice's and Metrics' generic
  actions, run by AshOban `scheduled_actions` on their cron (session
  2026-11-28-metrics-refresh-trigger, #22).

  Each takes the action's arguments and the job's actor (`system("oban")` from
  `Admin.ActorPersister`). It returns `{:ok, summary}` with the counts, or
  `{:error, reason}`, which fails the job so Oban retries it up to the
  schedule's `max_attempts`.
  """

  require Logger

  alias EhsEnforcement.Scraping.Agencies
  alias EhsEnforcement.Scraping.Api.{NrwCoordinator, SepaCoordinator}
  alias EhsEnforcement.Scraping.Hse.RawLoader
  alias EhsEnforcement.Scraping.ScrapeCoordinator

  @count_keys [
    :cases_created,
    :cases_updated,
    :cases_exist_total,
    :cases_found,
    :created,
    :updated,
    :errors_count
  ]

  @type summary :: %{required(:job) => atom(), optional(atom()) => term()}

  @doc "HSE cases through the coordinator (the daily and the weekly deep scrape)."
  @spec hse(atom(), map(), term()) :: {:ok, summary()} | {:error, term()}
  def hse(job, args, actor) do
    [
      agency: :hse,
      max_pages: args.max_pages,
      start_page: args.start_page,
      database: args.database,
      actor: actor
    ]
    |> ScrapeCoordinator.start_scraping_session()
    |> summarise(job)
  end

  @doc """
  HSE cases and notices from the raw store (`Scraping.Hse.RawLoader`), one
  batch. No store configured is a skip, not a failure.
  """
  @spec hse_raw(map(), term()) :: {:ok, summary()} | {:error, term()}
  def hse_raw(args, actor) do
    case RawLoader.run(RawLoader.store(), actor, max_lines: args.max_lines) do
      {:ok, summary} ->
        Logger.info("Scheduled job hse_raw completed", Map.to_list(summary))
        {:ok, Map.put(summary, :job, :hse_raw)}

      {:error, reason} ->
        summarise({:error, reason}, :hse_raw)
    end
  end

  @doc "EA court cases for a recent date range."
  @spec ea(map(), term()) :: {:ok, summary()} | {:error, term()}
  def ea(args, actor) do
    [
      agency: :ea,
      date_from: args.date_from,
      date_to: args.date_to,
      action_types: args.action_types,
      max_pages: args.max_pages,
      start_page: args.start_page,
      scrape_type: :scheduled,
      actor: actor
    ]
    |> ScrapeCoordinator.start_scraping_session()
    |> summarise(:ea)
  end

  @doc "NRW news articles."
  @spec nrw(map(), term()) :: {:ok, summary()} | {:error, term()}
  def nrw(args, actor) do
    Ecto.UUID.generate()
    |> NrwCoordinator.scrape_batch(args.limit, actor)
    |> summarise(:nrw)
  end

  @doc "SEPA penalties."
  @spec sepa(map(), term()) :: {:ok, summary()} | {:error, term()}
  def sepa(args, actor) do
    Ecto.UUID.generate()
    |> SepaCoordinator.scrape_batch(Atom.to_string(args.section), actor)
    |> summarise(:sepa)
  end

  @doc "CAA prosecutions (`:prosecutions`) or undertakings (`:undertakings`)."
  @spec caa(:prosecutions | :undertakings, map(), term()) :: {:ok, summary()} | {:error, term()}
  def caa(:prosecutions, args, actor) do
    [actor: actor]
    |> put_if(:years, args[:years])
    |> Agencies.Caa.scrape_prosecutions()
    |> summarise(:caa_prosecutions)
  end

  def caa(:undertakings, _args, actor) do
    [actor: actor]
    |> Agencies.Caa.scrape_undertakings()
    |> summarise(:caa_undertakings)
  end

  @doc "OPSS enforcement actions, ORR prosecutions, MCA prosecutions and FRA notices."
  @spec agency(:opss | :orr | :mca | :fra, map(), term()) :: {:ok, summary()} | {:error, term()}
  def agency(:opss, args, actor) do
    [data_type: :all, scrape_type: :scheduled, actor: actor]
    |> put_if(:periods, args[:periods])
    |> run_agency(Agencies.Opss, :opss)
  end

  def agency(:orr, args, actor) do
    [data_type: :prosecutions, scrape_type: :scheduled, actor: actor]
    |> put_if(:years, args[:years])
    |> run_agency(Agencies.Orr, :orr)
  end

  def agency(:mca, args, actor) do
    [scrape_type: :scheduled, actor: actor]
    |> put_if(:years, args[:years])
    |> run_agency(Agencies.Mca, :mca)
  end

  def agency(:fra, args, actor) do
    [
      since_date: args[:since_date] || Date.add(Date.utc_today(), -30),
      scrape_type: :scheduled,
      actor: actor
    ]
    |> put_if(:notice_type, args[:notice_type])
    |> run_agency(Agencies.Fra, :fra)
  end

  @doc "Recalculates the dashboard metrics."
  @spec metrics() :: {:ok, %{job: :metrics, periods_refreshed: non_neg_integer()}}
  def metrics do
    # refresh_all_metrics/1 returns {:ok, results} or raises, which fails the job
    {:ok, results} = EhsEnforcement.Enforcement.Metrics.refresh_all_metrics(:automation)
    {:ok, %{job: :metrics, periods_refreshed: length(results)}}
  end

  defp run_agency(opts, module, job) do
    with {:ok, validated} <- module.validate_params(opts) do
      validated |> module.start_scraping(%{}) |> summarise(job)
    end
  end

  @doc """
  The job's result from a coordinator's or agency's return. An `{:ok, session}`
  whose session ended `:failed` is a failure too, so the job is retried rather
  than marked completed.
  """
  @spec summarise({:ok, term()} | {:error, term()}, atom()) ::
          {:ok, summary()} | {:error, term()}
  def summarise({:ok, result}, job) do
    map = to_map(result)
    counts = Map.take(map, @count_keys)

    case Map.get(map, :status) do
      :failed ->
        Logger.error(
          "Scheduled job #{job} failed: its session ended :failed",
          Map.to_list(counts)
        )

        {:error, {:scrape_failed, job, counts}}

      _ ->
        Logger.info("Scheduled job #{job} completed", Map.to_list(counts))
        {:ok, Map.put(counts, :job, job)}
    end
  end

  def summarise({:error, reason}, job) do
    Logger.error("Scheduled job #{job} failed: #{inspect(reason)}")
    {:error, reason}
  end

  defp to_map(%_{} = struct), do: Map.from_struct(struct)
  defp to_map(%{} = map), do: map
  defp to_map(_), do: %{}

  defp put_if(opts, _key, nil), do: opts
  defp put_if(opts, key, value), do: Keyword.put(opts, key, value)
end
