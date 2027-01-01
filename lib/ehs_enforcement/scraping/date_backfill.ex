defmodule EhsEnforcement.Scraping.DateBackfill do
  @moduledoc """
  Finds the dates that live cases and notices are missing, from the sources
  their scrapers read (admin-production-split.md §4.4, step 6c), and sets them
  through `:correct_dates`. `mix ehs.backfill_dates` runs it.

  It never creates a row or changes a `regulator_id`. A re-scrape couldn't do
  this: the NRW and OPSS ids embed the date, so new ids would be duplicates.

  The rules, in order, for each undated row:
  - **hearing:** a case with a hearing date takes it as its action date (the
    scrapers' convention since 6c), with no fetch;
  - **OPSS notices:** the enforcement page is re-parsed, and each row is
    matched by its `regulator_id` with the date part removed;
  - **CAA:** the fiscal year's PDF DATE column (`CaaAiPdfParser.hearing_dates_from_layout/1`);
  - **NRW:** the article is re-fetched (the Wayback Machine's copy if NRW has
    taken it down), and the court date read from it. A prosecution (a court
    outcome in `offence_result`) with no court date takes the publication
    date, labelled `…-published`; a row with no court outcome is a gap;
  - **MCA:** the stored `offence_result` text ("was today (June 1) sentenced");
  - **ORR:** a date in the PDF's filename.

  A row no rule dates is a gap: reported, never guessed. A found date must be
  within 1990 to today.
  """

  require Ash.Query

  alias EhsEnforcement.Enforcement.{Case, Notice}
  alias EhsEnforcement.Scraping.Caa.{CaaAiPdfParser, CaaProsecutionScraper}
  alias EhsEnforcement.Scraping.Nrw.{NrwArticleParser, NrwNewsScraper}
  alias EhsEnforcement.Scraping.Opss.{OpssEnforcementScraper, OpssNoticeProcessor}
  alias EhsEnforcement.Scraping.Shared.CourtDate

  @pause_ms 1_000
  @earliest ~D[1990-01-01]

  defmodule Fix do
    @moduledoc "One row's dates, with the rule that found them."
    defstruct [:record, :table, :agency, :changes, :source]
  end

  defmodule Gap do
    @moduledoc "A row no rule could date."
    defstruct [:record, :table, :agency, :reason]
  end

  defmodule Check do
    @moduledoc """
    One NRW row's stored hearing date checked against its article
    (`DateBackfill.audit_nrw_hearing/3`). `class` is `:confirmed`,
    `:corrected`, `:published` or `:gap`.
    """
    defstruct [:record, :class, :published, :court_date, :reason]
  end

  @type fetchers :: %{
          opss_period: (String.t() -> {:ok, list()} | {:error, term()}),
          caa_text: (String.t() -> {:ok, String.t()} | {:error, term()}),
          nrw_article: (String.t() -> {:ok, map()} | {:error, term()})
        }

  @doc """
  Finds the dates. Returns `{fixes, gaps}`. Reads the DB and the sources only.
  `opts[:fetchers]` replaces the live fetches (tests).
  """
  @spec plan(term(), keyword()) :: {[%Fix{}], [%Gap{}]}
  def plan(actor, opts \\ []) do
    fetchers = Map.merge(live_fetchers(), Map.new(Keyword.get(opts, :fetchers, %{})))
    today = Keyword.get(opts, :today, Date.utc_today())

    cases = undated_cases(actor)
    notices = undated_notices(actor)
    sources = fetch_sources(cases, notices, fetchers)

    results =
      Enum.map(cases, &date_case(&1, sources)) ++ date_notices(notices, sources)

    results
    |> Enum.map(&check_range(&1, today))
    |> Enum.split_with(&match?(%Fix{}, &1))
  end

  @doc """
  Checks the stored hearing dates of the NRW cases with these ids against
  their articles (re-fetched, the Wayback copy if NRW took one down). The
  regex parser used to give a case with no court date in its text the
  article's publication date, unmarked (2026-11-30-enforcement-date-provenance).
  Each row gets one class:

  - `:confirmed`: the article's court date is the stored date;
  - `:corrected`: it gives another court date, which becomes a `Fix`;
  - `:published`: it gives none, and the stored date is the publication
    date (the 6c rule for a prosecution with no court date). Left as it is;
  - `:gap`: the article couldn't be read, or gives no court date and the
    stored date isn't its publication date. Left for a person.

  Returns `{checks, fixes}`. Reads the DB and the sources only; archived
  rows and rows of other agencies are skipped. `opts[:fetchers]` replaces the
  live fetches (tests).
  """
  @spec audit_nrw_hearing([String.t()], term(), keyword()) :: {[%Check{}], [%Fix{}]}
  def audit_nrw_hearing(ids, actor, opts \\ []) do
    fetchers = Map.merge(live_fetchers(), Map.new(Keyword.get(opts, :fetchers, %{})))
    today = Keyword.get(opts, :today, Date.utc_today())

    checks =
      Case
      |> Ash.Query.filter(id in ^ids and agency.code == :nrw)
      |> Ash.Query.load(:agency)
      |> Ash.Query.sort(:regulator_id)
      |> Ash.read!(actor: actor)
      |> Enum.map(&check_nrw(&1, fetch_article(&1, fetchers), today))
      |> hold_round_ups()

    fixes =
      for %Check{class: :corrected, record: r, court_date: date} <- checks,
          do: fix(r, "cases", both_dates(date), "nrw-audit-court-date")

    {checks, fixes}
  end

  @doc "The audit report: one CSV line per checked row."
  @spec audit_csv([%Check{}]) :: String.t()
  def audit_csv(checks) do
    header = "id,regulator_id,class,stored,published,court_date,reason,url"

    lines =
      for %Check{record: r} = c <- checks do
        csv([
          r.id,
          r.regulator_id,
          c.class,
          r.offence_hearing_date,
          c.published,
          c.court_date,
          c.reason,
          r.url
        ])
      end

    Enum.join([header | lines], "\n") <> "\n"
  end

  # A round-up article ("three major prosecutions") names several cases, each
  # with its own date, but gives the article one court date: when the cases
  # sharing a url have different stored dates, a correction is for a person.
  defp hold_round_ups(checks) do
    mixed =
      checks
      |> Enum.group_by(& &1.record.url)
      |> Enum.filter(fn {_url, group} ->
        group |> Enum.map(& &1.record.offence_hearing_date) |> Enum.uniq() |> length() > 1
      end)
      |> MapSet.new(fn {url, _} -> url end)

    Enum.map(checks, fn
      %Check{class: :corrected, record: %{url: url}} = c ->
        if MapSet.member?(mixed, url),
          do: %{c | class: :gap, reason: "round-up article: cases on it have different dates"},
          else: c

      c ->
        c
    end)
  end

  defp fetch_article(%{url: url}, fetchers) when is_binary(url), do: fetchers.nrw_article.(url)
  defp fetch_article(_record, _fetchers), do: {:error, :no_url}

  defp check_nrw(record, {:ok, %{publication_date: %Date{} = published} = article}, today) do
    court = NrwArticleParser.court_date(article.content, article)
    stored = record.offence_hearing_date
    base = %Check{record: record, published: published, court_date: court}

    cond do
      court == stored ->
        %{base | class: :confirmed}

      match?(%Date{}, court) and in_range?(court, today) ->
        %{base | class: :corrected}

      match?(%Date{}, court) ->
        %{base | class: :gap, reason: "court date out of range"}

      stored == published ->
        %{base | class: :published}

      true ->
        %{
          base
          | class: :gap,
            reason: "no court date, and the stored date isn't the publication date"
        }
    end
  end

  defp check_nrw(record, {:ok, _article}, _today),
    do: %Check{record: record, class: :gap, reason: "no publication date in the article"}

  defp check_nrw(record, {:error, reason}, _today),
    do: %Check{record: record, class: :gap, reason: "article: #{inspect(reason)}"}

  @doc """
  Archives the cases with these ids (a tombstone: they never publish). For
  rows a person has reviewed as not being prosecutions. Returns `{archived, errors}`.
  """
  @spec archive_cases([String.t()], term()) :: {non_neg_integer(), [{String.t(), term()}]}
  def archive_cases(ids, actor) do
    Enum.reduce(ids, {0, []}, fn id, {n, errors} ->
      with {:ok, record} <- Ash.get(Case, id, actor: actor),
           :ok <- Ash.destroy(record, actor: actor) do
        {n + 1, errors}
      else
        {:error, error} -> {n, [{id, error} | errors]}
      end
    end)
  end

  @doc "Writes every fix through `:correct_dates`. Returns `{updated, errors}`."
  @spec apply_fixes([%Fix{}], term()) :: {non_neg_integer(), [{String.t(), term()}]}
  def apply_fixes(fixes, actor) do
    Enum.reduce(fixes, {0, []}, fn %Fix{record: record, changes: changes}, {n, errors} ->
      record
      |> Ash.Changeset.for_update(:correct_dates, changes, actor: actor)
      |> Ash.update()
      |> case do
        {:ok, _} -> {n + 1, errors}
        {:error, error} -> {n, [{record.id, error} | errors]}
      end
    end)
  end

  @doc "The report: one CSV line per fix and gap."
  @spec report_csv([%Fix{}], [%Gap{}]) :: String.t()
  def report_csv(fixes, gaps) do
    header = "id,table,agency,regulator_id,field,old,new,source"

    fix_lines =
      for %Fix{record: r} = f <- fixes, {field, new} <- Enum.sort(f.changes) do
        csv([r.id, f.table, f.agency, r.regulator_id, field, Map.get(r, field), new, f.source])
      end

    gap_lines =
      for %Gap{record: r} = g <- gaps do
        csv([r.id, g.table, g.agency, r.regulator_id, "", "", "", "gap: " <> g.reason])
      end

    Enum.join([header | fix_lines ++ gap_lines], "\n") <> "\n"
  end

  @doc "Counts per `{table, agency, source}`, gaps as source `gap`."
  @spec summary([%Fix{}], [%Gap{}]) :: %{{String.t(), String.t(), String.t()} => pos_integer()}
  def summary(fixes, gaps) do
    Enum.frequencies(
      Enum.map(fixes, &{&1.table, &1.agency, &1.source}) ++
        Enum.map(gaps, &{&1.table, &1.agency, "gap"})
    )
  end

  # --- the rows -----------------------------------------------------------

  defp undated_cases(actor) do
    Case
    |> Ash.Query.filter(is_nil(offence_action_date))
    |> Ash.Query.load(:agency)
    |> Ash.read!(actor: actor)
  end

  defp undated_notices(actor) do
    Notice
    |> Ash.Query.filter(is_nil(notice_date) and is_nil(offence_action_date))
    |> Ash.Query.load(:agency)
    |> Ash.read!(actor: actor)
  end

  # --- the sources: each fetched once ------------------------------------

  defp fetch_sources(cases, notices, fetchers) do
    undated = Enum.reject(cases, &match?(%Date{}, &1.offence_hearing_date))

    caa =
      for c <- undated,
          agency_code(c) == "caa",
          fy = caa_fiscal_year(c),
          uniq: true,
          do: {:caa, fy}

    nrw =
      for c <- undated, agency_code(c) == "nrw", is_binary(c.url), uniq: true, do: {:nrw, c.url}

    opss =
      for n <- notices, agency_code(n) == "opss", p = opss_period(n), uniq: true, do: {:opss, p}

    Map.new(caa ++ nrw ++ opss, fn
      {:caa, fy} = key -> {key, fetchers.caa_text.(fy)}
      {:nrw, url} = key -> {key, fetchers.nrw_article.(url)}
      {:opss, period} = key -> {key, fetchers.opss_period.(period)}
    end)
  end

  defp caa_fiscal_year(c) do
    case Regex.run(~r/^caa_ai_(\d{4})(\d{4})_/, c.regulator_id || "") do
      [_, y1, y2] -> "#{y1}-#{y2}"
      _ -> nil
    end
  end

  defp opss_period(%{url: url}) when is_binary(url), do: url |> String.split("/") |> List.last()
  defp opss_period(_), do: nil

  # --- cases --------------------------------------------------------------

  defp date_case(%{offence_hearing_date: %Date{} = hearing} = c, _sources),
    do: fix(c, "cases", %{offence_action_date: hearing}, "hearing")

  defp date_case(c, sources) do
    case agency_code(c) do
      "caa" -> caa_date(c, sources)
      "nrw" -> nrw_date(c, sources)
      "mca" -> mca_date(c)
      "orr" -> orr_date(c)
      code -> gap(c, "cases", "no rule for #{code}")
    end
  end

  # caa_ai_20192020_jonathan_clark_00000000
  defp caa_date(c, sources) do
    with [_, slug] <- Regex.run(~r/^caa_ai_\d{8}_(.+)_\d{8}$/, c.regulator_id || ""),
         {:ok, text} <- Map.get(sources, {:caa, caa_fiscal_year(c)}),
         %Date{} = date <-
           Map.get(CaaAiPdfParser.hearing_dates_from_layout(text), CaaAiPdfParser.name_key(slug)) do
      fix(c, "cases", both_dates(date), "caa-pdf-date-column")
    else
      {:error, reason} -> gap(c, "cases", "CAA PDF: #{inspect(reason)}")
      _ -> gap(c, "cases", "CAA: no DATE column row for this defendant")
    end
  end

  defp nrw_date(c, sources) do
    with url when is_binary(url) <- c.url,
         {:ok, article} <- Map.get(sources, {:nrw, url}),
         %Date{} = published <- article.publication_date do
      prefix = if Map.get(article, :archived), do: "nrw-archived-article", else: "nrw-article"

      case CourtDate.from_text(article.content, published, today: true) do
        %Date{} = date -> fix(c, "cases", both_dates(date), prefix <> "-court-date")
        nil -> nrw_published(c, published, prefix)
      end
    else
      {:error, reason} -> gap(c, "cases", "NRW article: #{inspect(reason)}")
      nil -> gap(c, "cases", "NRW: no publication date in the article")
      _ -> gap(c, "cases", "NRW: no url")
    end
  end

  # Jason, 2026-11-30: a real prosecution whose article gives no court date
  # takes the publication date (labelled). A row with no court outcome isn't
  # a prosecution: it's left for review (and archiving), never dated.
  @court_outcome ~r/\b(fined|ordered to pay|sentence[ds]?|custodial|guilty|convicted|court|costs)\b/i

  defp nrw_published(c, published, prefix) do
    if is_binary(c.offence_result) and Regex.match?(@court_outcome, c.offence_result),
      do: fix(c, "cases", both_dates(published), prefix <> "-published"),
      else: gap(c, "cases", "NRW: no court outcome in the row (not a prosecution?)")
  end

  # mca_2021_trevor_bailey_00000000
  defp mca_date(c) do
    with [_, year] <- Regex.run(~r/^mca_(\d{4})_/, c.regulator_id),
         %Date{} = date <-
           CourtDate.from_text(c.offence_result, Date.new!(String.to_integer(year), 12, 31)) do
      fix(c, "cases", both_dates(date), "mca-result-text")
    else
      _ -> gap(c, "cases", "MCA: no court date in the stored text")
    end
  end

  defp orr_date(c) do
    with url when is_binary(url) <- c.url,
         [_, y, m, d] <- Regex.run(~r/(\d{4})-(\d{2})-(\d{2})[^\/]*\.pdf$/, url),
         {:ok, date} <- Date.new(String.to_integer(y), String.to_integer(m), String.to_integer(d)) do
      fix(c, "cases", both_dates(date), "orr-pdf-filename")
    else
      _ -> gap(c, "cases", "ORR: no date in the PDF filename")
    end
  end

  defp both_dates(date), do: %{offence_hearing_date: date, offence_action_date: date}

  # --- OPSS notices --------------------------------------------------------

  defp date_notices(notices, sources) do
    notices
    |> Enum.group_by(&agency_code/1)
    |> Enum.flat_map(fn
      {"opss", rows} -> opss_dates(rows, sources)
      {code, rows} -> Enum.map(rows, &gap(&1, "notices", "no rule for #{code}"))
    end)
  end

  defp opss_dates(rows, sources) do
    rows
    |> Enum.group_by(&opss_period/1)
    |> Enum.flat_map(fn {period, rows} ->
      case period && Map.get(sources, {:opss, period}) do
        {:ok, actions} ->
          dates = opss_dates_by_key(actions)
          Enum.map(rows, &opss_fix(&1, dates))

        {:error, reason} ->
          Enum.map(rows, &gap(&1, "notices", "OPSS page: #{inspect(reason)}"))

        nil ->
          Enum.map(rows, &gap(&1, "notices", "OPSS: no url"))
      end
    end)
  end

  defp opss_dates_by_key(actions) do
    for %{action_date: %Date{} = date} = action <- actions, into: %{} do
      {opss_key(OpssNoticeProcessor.generate_regulator_id(action)), date}
    end
  end

  defp opss_fix(notice, dates) do
    case Map.get(dates, opss_key(notice.regulator_id)) do
      %Date{} = date ->
        fix(notice, "notices", %{notice_date: date, offence_action_date: date}, "opss-page")

      nil ->
        gap(notice, "notices", "OPSS: no dated entry on the page matches")
    end
  end

  # The id without its date part: opss_<type>_<YYYYMMDD>_<business>.
  defp opss_key(regulator_id) do
    case Regex.run(~r/^(opss_.+?)_\d{8}_(.+)$/, regulator_id || "") do
      [_, type, business] -> {type, business}
      _ -> regulator_id
    end
  end

  # --- helpers --------------------------------------------------------------

  defp check_range(%Fix{changes: changes} = f, today) do
    if Enum.all?(Map.values(changes), &in_range?(&1, today)),
      do: f,
      else:
        gap(f.record, f.table, "#{f.source} gave a date outside 1990..today: #{inspect(changes)}")
  end

  defp check_range(gap, _today), do: gap

  defp in_range?(date, today),
    do: Date.compare(date, @earliest) != :lt and Date.compare(date, today) != :gt

  defp fix(record, table, changes, source),
    do: %Fix{
      record: record,
      table: table,
      agency: agency_code(record),
      changes: changes,
      source: source
    }

  defp gap(record, table, reason),
    do: %Gap{record: record, table: table, agency: agency_code(record), reason: reason}

  defp agency_code(%{agency: %{code: code}}), do: to_string(code)
  defp agency_code(_), do: "unknown"

  # A pause before each live fetch: the scrapers' own rate.
  defp live_fetchers do
    %{
      opss_period: fn period -> pause(fn -> OpssEnforcementScraper.scrape_period(period) end) end,
      caa_text: fn fy -> pause(fn -> CaaProsecutionScraper.extract_pdf_text(fy) end) end,
      nrw_article: fn url -> pause(fn -> nrw_live_or_archived(url) end) end
    }
  end

  # NRW has taken some older articles down (404): the Wayback Machine's copy
  # is the same source page. `id_` asks for the page as captured, unwrapped.
  defp nrw_live_or_archived(url) do
    case NrwNewsScraper.fetch_and_parse_article(url) do
      {:error, {:http_error, 404}} -> pause(fn -> nrw_archived(url) end)
      result -> result
    end
  end

  defp nrw_archived(url) do
    with {:ok,
          %{status: 200, body: %{"archived_snapshots" => %{"closest" => %{"timestamp" => ts}}}}} <-
           Req.get("https://archive.org/wayback/available", params: [url: url]),
         {:ok, %{status: 200, body: html}} when is_binary(html) <-
           Req.get("https://web.archive.org/web/#{ts}id_/#{url}", receive_timeout: 30_000),
         {:ok, article} <- NrwNewsScraper.parse_article_html(html, url) do
      {:ok, Map.put(article, :archived, ts)}
    else
      _ -> {:error, :not_live_or_archived}
    end
  end

  defp pause(fun) do
    Process.sleep(@pause_ms)
    fun.()
  end

  defp csv(fields) do
    Enum.map_join(fields, ",", fn
      nil -> ""
      value -> value |> to_string() |> csv_field()
    end)
  end

  defp csv_field(s) do
    if String.contains?(s, [",", "\"", "\n"]),
      do: "\"" <> String.replace(s, "\"", "\"\"") <> "\"",
      else: s
  end
end
