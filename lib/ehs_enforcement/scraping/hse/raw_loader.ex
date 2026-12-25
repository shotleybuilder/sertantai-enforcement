defmodule EhsEnforcement.Scraping.Hse.RawLoader do
  @moduledoc """
  Loads HSE cases and notices from the raw store (`Scraping.Hse.RawStore`)
  into the working copy, with no HTTP call: prod can't reach HSE, so
  `tools/hse-pull` pulls on Jason's PC and pushes the store to the VPS
  (session 2026-12-03-hse-raw-load).

  One `run/3` is one batch: the index lines after the cursor
  (`Scraping.RawStoreCursor`, name "hse"), each record they name loaded once,
  then the cursor moved past them.

  - **A case** is built from its folder alone (`case`, `breaches`, `linked`)
    and goes through `CaseProcessor.process_and_create_case/2`, which updates
    a case that already exists.
  - **A notice** is built from `notice` and `breaches` and goes through
    `NoticeProcessor.process_enriched/2` and `upsert_notice_from_processed/2`.
  - **A record that fails** is logged and counted, and the cursor still moves
    past it: it loads again when its file changes, or on a `reset`.
  """

  require Logger
  require Ash.Query

  alias EhsEnforcement.Scraping.Hse.{
    CaseProcessor,
    CaseScraper,
    NoticeProcessor,
    NoticeScraper,
    RawStore
  }

  alias EhsEnforcement.Scraping.RawStoreCursor

  @cursor "hse"
  @max_lines 2_000

  @type summary :: %{
          optional(:skipped) => atom(),
          optional(atom()) => non_neg_integer()
        }

  @doc """
  The configured store (`HSE_RAW_STORE`, `config :ehs_enforcement,
  :hse_raw_store`), or nil.
  """
  @spec store() :: Path.t() | nil
  def store, do: Application.get_env(:ehs_enforcement, :hse_raw_store)

  @doc """
  Loads one batch of up to `:max_lines` index lines (default #{@max_lines}).
  Returns `{:ok, summary}` with the counts and the new offset, `{:ok,
  %{skipped: :no_store}}` when the store isn't there, or `{:error, reason}`
  when the index can't be read (the cursor doesn't move).
  """
  @spec run(Path.t() | nil, term(), keyword()) :: {:ok, summary()} | {:error, term()}
  def run(store, actor, opts \\ [])

  def run(nil, _actor, _opts), do: {:ok, %{skipped: :no_store}}

  def run(store, actor, opts) do
    if File.regular?(RawStore.index_path(store)) do
      load_batch(store, actor, Keyword.get(opts, :max_lines, @max_lines))
    else
      {:ok, %{skipped: :no_store}}
    end
  end

  @doc "Puts the cursor back to the start, so the next run re-reads every line."
  @spec reset(term()) :: :ok | {:error, term()}
  def reset(actor) do
    case cursor(actor) do
      {:ok, nil} ->
        :ok

      {:ok, cursor} ->
        with {:ok, _} <- Ash.update(cursor, %{}, action: :reset, actor: actor), do: :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp load_batch(store, actor, max_lines) do
    with {:ok, cursor} <- cursor(actor),
         offset = if(cursor, do: cursor.byte_offset, else: 0),
         {:ok, lines, new_offset} <- RawStore.read_new(store, offset, max_lines) do
      counts =
        lines
        |> RawStore.records()
        |> Enum.reduce(empty_counts(), fn record, acc ->
          tally(acc, record, load(store, record, actor))
        end)

      with {:ok, _} <- advance(cursor, lines, new_offset, actor) do
        summary = Map.merge(counts, %{lines: length(lines), offset: new_offset})
        if lines != [], do: Logger.info("HSE raw load: #{inspect(summary)}")
        {:ok, summary}
      end
    end
  end

  defp empty_counts, do: %{cases: 0, notices: 0, created: 0, updated: 0, withdrawn: 0, errors: 0}

  defp tally(acc, {kind, _dir}, result) do
    key = if kind == :case, do: :cases, else: :notices
    acc = Map.update!(acc, key, &(&1 + 1))

    case result do
      :created -> Map.update!(acc, :created, &(&1 + 1))
      :updated -> Map.update!(acc, :updated, &(&1 + 1))
      :withdrawn -> Map.update!(acc, :withdrawn, &(&1 + 1))
      :error -> Map.update!(acc, :errors, &(&1 + 1))
    end
  end

  # ── One record ───────────────────────────────────────────────────────────

  defp load(store, {:case, dir}, actor) do
    with {:ok, %{} = detail} <- read_detail(store, dir, "case.json.gz"),
         {:ok, breaches} <- RawStore.read_json(store, Path.join(dir, "breaches.json.gz")),
         {:ok, linked} <- RawStore.read_json(store, Path.join(dir, "linked.json.gz")) do
      basic = CaseScraper.basic_from_detail(detail)
      related = CaseScraper.related_from(linked, basic.regulator_id)
      details = CaseScraper.details_from(detail, List.wrap(breaches), related)

      basic
      |> Map.merge(details)
      |> CaseProcessor.process_and_create_case(actor)
      |> case_result(dir)
    else
      other -> failed(dir, other)
    end
  end

  defp load(store, {:notice, dir}, actor) do
    with {:ok, %{} = detail} <- read_detail(store, dir, "notice.json.gz"),
         {:ok, breaches} <- RawStore.read_json(store, Path.join(dir, "breaches.json.gz")),
         notice =
           detail
           |> NoticeScraper.basic_from_detail()
           |> Map.merge(NoticeScraper.notice_details_from(detail))
           |> Map.merge(NoticeScraper.breaches_from(breaches)),
         {:ok, processed} <- NoticeProcessor.process_enriched(notice, actor),
         {:ok, result, _notice} <- NoticeProcessor.upsert_notice_from_processed(processed, actor) do
      result
    else
      other -> failed(dir, other)
    end
  end

  defp case_result({:ok, case_record}, _dir),
    do: if(case_record.__metadata__[:scrape_result] == :updated, do: :updated, else: :created)

  defp case_result({:error, reason} = error, dir) do
    if CaseProcessor.duplicate_error?(reason), do: :updated, else: failed(dir, error)
  end

  # HSE answers `null` for a case or notice it has taken off its register;
  # hse-pull stores that as the current body (an earlier timestamped copy
  # keeps the record). That's a withdrawal, not a failure.
  defp read_detail(store, dir, file) do
    case RawStore.read_json(store, Path.join(dir, file)) do
      {:ok, nil} -> {:withdrawn, dir}
      other -> other
    end
  end

  defp failed(_dir, {:withdrawn, dir}) do
    Logger.warning("HSE raw load: #{dir} withdrawn by HSE (its current body is null); skipped")
    :withdrawn
  end

  defp failed(dir, other) do
    Logger.error("HSE raw load: #{dir} failed: #{inspect(other, limit: 20)}")
    :error
  end

  # ── The cursor ───────────────────────────────────────────────────────────

  defp cursor(actor) do
    RawStoreCursor
    |> Ash.Query.filter(name == ^@cursor)
    |> Ash.read_one(actor: actor)
  end

  defp advance(_cursor, [], _offset, _actor), do: {:ok, :unchanged}

  defp advance(cursor, lines, offset, actor) do
    attrs = %{
      name: @cursor,
      byte_offset: offset,
      lines_read: if(cursor, do: cursor.lines_read, else: 0) + length(lines),
      last_line_ts: List.last(lines)["ts"]
    }

    Ash.create(RawStoreCursor, attrs, action: :advance, actor: actor)
  end
end
