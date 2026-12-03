defmodule EhsEnforcement.Scraping.Hse.CaseScraper do
  @moduledoc """
  HSE case scraping service.

  Reads HSE's public register of convictions through its JSON API
  (`Scraping.Hse.Api`; the old ASP register host was retired in 2026, #23):
  - a search page gives the basic cases (10 a page, newest first);
  - `GetCaseById`, `GetBreachesByCaseId` and `GetLinkedCasesByCaseId` give the details.

  The `database` option is "convictions" (the current register, up to 1 year)
  or "history" (1–10 years). Results are `%ScrapedCase{}` structs, the shape
  the processors have always taken.
  """

  require Logger

  alias EhsEnforcement.Scraping.Hse.Api
  alias EhsEnforcement.Scraping.Shared.MonetaryParser

  @default_database "convictions"

  defmodule ScrapedCase do
    @moduledoc "Struct representing a scraped HSE case before processing"

    @derive Jason.Encoder
    defstruct [
      :regulator_id,
      :offender_name,
      :offence_action_date,
      :offender_local_authority,
      :offender_main_activity,
      :offender_industry,
      :offence_result,
      :offence_fine,
      :offence_costs,
      :offence_hearing_date,
      :offence_breaches,
      :offence_number,
      :regulator_function,
      :related_cases,
      :page_number,
      :scrape_timestamp
    ]
  end

  @doc """
  Scrape one page of HSE cases (basic info only).

  Returns {:ok, [%ScrapedCase{}]}. Call scrape_case_details/2 for each case to
  get full details.
  """
  def scrape_page_basic(page_number, opts \\ []) do
    database = Keyword.get(opts, :database, @default_database)

    Logger.info("Scraping HSE cases (basic) - page #{page_number}, database: #{database}")

    with {:ok, body} <- Api.case_search(page_number, database, api_opts(opts)),
         {:ok, cases} <- parse_search_results(body, page_number) do
      Logger.info("Successfully scraped #{length(cases)} basic cases from page #{page_number}")
      {:ok, cases}
    else
      {:error, reason} = error ->
        Logger.error("Failed to scrape basic cases from page #{page_number}: #{inspect(reason)}")
        error
    end
  end

  @doc """
  Scrape one page of HSE cases, each enriched with its details.

  Returns {:ok, [%ScrapedCase{}]} or {:error, reason}
  """
  def scrape_page(page_number, opts \\ []) do
    with {:ok, cases} <- scrape_page_basic(page_number, opts) do
      {:ok, Enum.map(cases, &enrich(&1, opts))}
    end
  end

  @doc """
  Get the details of one case: a map of the `ScrapedCase` fields the search
  page doesn't have (industry, fine, costs, breaches, hearing, related cases).

  Returns {:ok, map} or {:error, reason}
  """
  def scrape_case_details(regulator_id, database) do
    scrape_case_details(regulator_id, database, [])
  end

  def scrape_case_details(regulator_id, _database, opts) do
    Logger.debug("Fetching case details for #{regulator_id}")
    api_opts = api_opts(opts)

    with {:ok, detail} <- Api.case_by_id(regulator_id, api_opts),
         {:ok, breaches} <- Api.case_breaches(regulator_id, api_opts) do
      related = related_cases(regulator_id, api_opts)
      {:ok, details_from(detail, breaches, related)}
    else
      {:error, reason} = error ->
        Logger.error("Failed to fetch case details for #{regulator_id}: #{inspect(reason)}")
        error
    end
  end

  @doc """
  Scrape a specific HSE case by regulator ID (the HSE case number).

  Returns {:ok, %ScrapedCase{}} or {:error, reason}
  """
  def scrape_case_by_id(regulator_id, opts \\ []) do
    Logger.info("Scraping HSE case by ID: #{regulator_id}")

    case Api.case_by_id(regulator_id, api_opts(opts)) do
      {:ok, %{"caseNo" => _} = detail} ->
        {:ok, enrich(basic_from_detail(detail), opts)}

      {:ok, _} ->
        {:error, :case_not_found}

      {:error, {:http_error, 404}} ->
        {:error, :case_not_found}

      {:error, reason} = error ->
        Logger.error("Failed to scrape case #{regulator_id}: #{inspect(reason)}")
        error
    end
  end

  @doc """
  Check if a case already exists in the database via Ash.

  Returns {:ok, boolean} or {:error, reason}
  """
  def case_exists?(regulator_id, actor) do
    alias EhsEnforcement.Enforcement.Case
    require Ash.Query

    query =
      Case
      |> Ash.Query.filter(regulator_id == ^regulator_id)
      |> Ash.Query.limit(1)

    case Ash.read(query, actor: actor) do
      {:ok, []} -> {:ok, false}
      {:ok, [_case]} -> {:ok, true}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Batch check if multiple cases exist in the database.

  Returns {:ok, %{regulator_id => boolean}} or {:error, reason}
  """
  def cases_exist?(regulator_ids, actor) when is_list(regulator_ids) do
    results =
      Enum.reduce(regulator_ids, %{}, fn regulator_id, acc ->
        case case_exists?(regulator_id, actor) do
          {:ok, exists?} -> Map.put(acc, regulator_id, exists?)
          # Assume doesn't exist on error
          {:error, _} -> Map.put(acc, regulator_id, false)
        end
      end)

    {:ok, results}
  rescue
    error -> {:error, error}
  end

  @doc """
  The `ScrapedCase` fields from a case's detail, its breaches and its related
  case numbers (`"HSE_<no>"` joined with ","). Public for the tests.
  """
  @spec details_from(map(), list(), String.t() | nil) :: map()
  def details_from(detail, breaches, related) do
    breaches = Enum.sort_by(breaches, &(Api.value(&1, "breachId") || ""))
    last = List.last(breaches) || %{}

    %{
      offender_industry: Api.value(detail, "industry"),
      offender_local_authority: Api.value(detail, "localAuthority"),
      offender_main_activity: Api.value(detail, "mainActivity"),
      offence_fine: money(detail, "totalFine"),
      offence_costs: money(detail, "costsAwdHse"),
      offence_number: length(breaches),
      offence_breaches: breaches |> Enum.map(&breach_text/1) |> Enum.reject(&is_nil/1) |> join(),
      offence_result: Api.value(last, "hearingResult"),
      offence_hearing_date: Api.date(last, "hearingDate"),
      related_cases: related
    }
    |> Map.reject(fn {_k, v} -> is_nil(v) end)
  end

  @doc """
  The basic `%ScrapedCase{}` (the search row's fields) from a `GetCaseById`
  body. Its `dateOffenceStarted` is the search row's `offenceDate`. Used by
  `scrape_case_by_id/2` and the raw-store loader.
  """
  @spec basic_from_detail(map()) :: %ScrapedCase{}
  def basic_from_detail(detail) do
    %ScrapedCase{
      regulator_id: Api.value(detail, "caseNo"),
      offender_name: Api.value(detail, "defendant"),
      offence_action_date: Api.date(detail, "dateOffenceStarted"),
      offender_local_authority: Api.value(detail, "localAuthority"),
      offender_main_activity: Api.value(detail, "mainActivity"),
      scrape_timestamp: DateTime.utc_now()
    }
  end

  @doc """
  The `related_cases` string from a `GetLinkedCasesByCaseId` body: the other
  case numbers as `"HSE_<no>"` joined with ",", or nil.
  """
  @spec related_from(term(), String.t()) :: String.t() | nil
  def related_from(linked, case_no) when is_list(linked) do
    linked
    |> Enum.map(&Api.value(&1, "linkedCaseNo"))
    |> Enum.reject(&(is_nil(&1) or &1 == case_no))
    |> Enum.uniq()
    |> Enum.map_join(",", &("HSE_" <> &1))
    |> blank_to_nil()
  end

  def related_from(_linked, _case_no), do: nil

  # Private functions

  defp api_opts(opts), do: Keyword.take(opts, [:actor, :config, :req_options, :retry_delay_ms])

  defp parse_search_results(%{"caseData" => rows}, page_number) when is_list(rows) do
    timestamp = DateTime.utc_now()

    cases =
      for row <- rows, Api.value(row, "caseNo") do
        %ScrapedCase{
          regulator_id: Api.value(row, "caseNo"),
          offender_name: Api.value(row, "defendant"),
          offence_action_date: Api.date(row, "offenceDate"),
          offender_local_authority: Api.value(row, "localAuthority"),
          offender_main_activity: Api.value(row, "mainActivity"),
          page_number: page_number,
          scrape_timestamp: timestamp
        }
      end

    {:ok, cases}
  end

  defp parse_search_results(body, _page_number),
    do: {:error, {:unexpected_body, inspect(body, limit: 5)}}

  # A case whose details fail keeps its basic fields (as the HTML scraper did)
  defp enrich(%ScrapedCase{} = case_data, opts) do
    case scrape_case_details(case_data.regulator_id, nil, opts) do
      {:ok, details} -> Map.merge(case_data, details)
      {:error, _} -> case_data
    end
  end

  defp related_cases(case_no, api_opts) do
    case Api.linked_cases(case_no, api_opts) do
      {:ok, linked} -> related_from(linked, case_no)
      _ -> nil
    end
  end

  # The breach's legislation: the Act, or the Regulations when there's no Act
  defp breach_text(breach), do: Api.value(breach, "act") || Api.value(breach, "regulation")

  defp join([]), do: nil
  defp join(texts), do: Enum.join(texts, "; ")

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(s), do: s

  defp money(map, key) do
    case Api.value(map, key) do
      nil -> nil
      v -> MonetaryParser.parse_monetary_amount(v)
    end
  end
end
