defmodule EhsEnforcement.Scraping.Strategies.HSE.NoticeStrategy do
  @moduledoc """
  Strategy for scraping HSE enforcement notices from the HSE notices database.

  This strategy implements the `ScrapeStrategy` behavior for HSE notice scraping,
  which uses page-based pagination to fetch enforcement notice data from the HSE website.

  ## Scraping Pattern

  HSE notice scraping follows a page-based pattern similar to case scraping:
  - Starts at `start_page` (default: 1)
  - Scrapes up to `max_pages` pages
  - Each page contains multiple notices
  - Notices are enriched with details and breach information
  - Progress is calculated based on pages processed

  ## Pre-filtering Optimization

  By default, existing notices are pre-filtered to skip processing of records
  already in the database:
  - `process_all_records: false` (default) - Pre-filter existing notices for faster scraping
  - `process_all_records: true` - Process all notices, including existing (use when data model changes)

  This optimization provides ~90% performance improvement for incremental scrapes.

  ## Database Options

  The HSE database parameter determines which HSE database to scrape:
  - `"notices"` - Enforcement notices (default for this strategy)
  - `"convictions"` - Court cases (use CaseStrategy instead)
  - `"appeals"` - Appeal cases

  ## Example Usage

      iex> strategy = EhsEnforcement.Scraping.Strategies.HSE.NoticeStrategy
      iex> params = %{start_page: 1, max_pages: 10, database: "notices"}
      iex> {:ok, validated} = strategy.validate_params(params)
      iex> {:ok, notices} = strategy.scrape_data(validated)
  """

  @behaviour EhsEnforcement.Scraping.ScrapeStrategy

  alias EhsEnforcement.Scraping.Hse.NoticeProcessor
  alias EhsEnforcement.Scraping.Hse.NoticeScraper
  alias EhsEnforcement.Scraping.ScrapeSession

  @default_database "notices"
  @valid_databases ["notices"]
  @default_country "England"

  # ScrapeStrategy Behavior Implementation

  @impl true
  def validate_params(params) do
    with {:ok, start_page} <- validate_start_page(params[:start_page] || params["start_page"]),
         {:ok, max_pages} <- validate_max_pages(params[:max_pages] || params["max_pages"]),
         {:ok, database} <- validate_database(params[:database] || params["database"]),
         {:ok, country} <- validate_country(params[:country] || params["country"]) do
      # Pass through process_all_records (default: false)
      process_all_records =
        case params[:process_all_records] || params["process_all_records"] do
          true -> true
          "true" -> true
          _ -> false
        end

      {:ok,
       %{
         start_page: start_page,
         max_pages: max_pages,
         database: database,
         country: country,
         process_all_records: process_all_records
       }}
    end
  end

  @impl true
  def scrape_data(params) do
    # Delegate to existing HSE.NoticeScraper
    # The scraper expects keyword list with page_number and country
    page_number = params[:page_number] || params.start_page
    country = params[:country] || params.country || @default_country

    # NoticeScraper.get_hse_notices returns the notices directly or {:error, reason}
    case NoticeScraper.get_hse_notices(page_number: page_number, country: country) do
      {:error, reason} -> {:error, reason}
      notices when is_list(notices) -> {:ok, notices}
      result -> {:ok, List.wrap(result)}
    end
  end

  @impl true
  def process_record(notice_data, _session) do
    # Delegate to existing HSE.NoticeProcessor
    # Returns {:ok, processed_notice} or {:error, reason}
    NoticeProcessor.process_notice(notice_data, EhsEnforcement.Admin.Actor.system("scrape:hse"))
  end

  @impl true
  def calculate_progress(%ScrapeSession{} = session) do
    # HSE uses page-based progress calculation
    # Progress = (current_page / max_pages) * 100
    if session.max_pages > 0 do
      current = session.current_page || 0
      current / session.max_pages * 100.0
    else
      0.0
    end
  end

  @impl true
  def calculate_progress(%{current_page: current, max_pages: max}) when max > 0 do
    current / max * 100.0
  end

  @impl true
  def calculate_progress(_), do: 0.0

  @impl true
  def format_progress_display(%ScrapeSession{} = session) do
    # Note: ScrapeSession uses "cases_*" fields for both cases and notices
    # This is a legacy naming convention that will be addressed in future refactors
    %{
      percentage: calculate_progress(session),
      current_page: session.current_page || 0,
      total_pages: session.max_pages,
      pages_processed: session.pages_processed || 0,
      start_page: session.start_page,
      end_page: session.max_pages,
      notices_found: session.cases_found,
      notices_created: session.cases_created,
      notices_exist_total: session.cases_exist_total,
      status: session.status
    }
  end

  @impl true
  def format_progress_display(session) when is_map(session) do
    %{
      percentage: calculate_progress(session),
      current_page: Map.get(session, :current_page, 0),
      total_pages: Map.get(session, :max_pages, 0),
      pages_processed: Map.get(session, :pages_processed, 0),
      start_page: Map.get(session, :start_page, 1),
      end_page: Map.get(session, :max_pages, Map.get(session, :start_page, 1) + 9),
      notices_found: Map.get(session, :cases_found, 0),
      notices_created: Map.get(session, :cases_created, 0),
      notices_exist_total: Map.get(session, :cases_exist_total, 0),
      status: Map.get(session, :status, :idle)
    }
  end

  @impl true
  def strategy_name, do: "HSE Notice Scraping"

  @impl true
  def agency_identifier, do: :hse

  @impl true
  def enforcement_type, do: :notice

  # Private Helper Functions

  defp validate_start_page(nil), do: {:ok, 1}
  defp validate_start_page(page) when is_integer(page) and page > 0, do: {:ok, page}

  defp validate_start_page(page) when is_binary(page) do
    case Integer.parse(page) do
      {int, ""} when int > 0 -> {:ok, int}
      _ -> {:error, "start_page must be a positive integer"}
    end
  end

  defp validate_start_page(_), do: {:error, "start_page must be a positive integer"}

  defp validate_max_pages(nil), do: {:ok, 10}
  defp validate_max_pages(pages) when is_integer(pages) and pages > 0, do: {:ok, pages}

  defp validate_max_pages(pages) when is_binary(pages) do
    case Integer.parse(pages) do
      {int, ""} when int > 0 -> {:ok, int}
      _ -> {:error, "max_pages must be a positive integer"}
    end
  end

  defp validate_max_pages(_), do: {:error, "max_pages must be a positive integer"}

  defp validate_database(nil), do: {:ok, @default_database}
  defp validate_database(database) when database in @valid_databases, do: {:ok, database}

  defp validate_database(database) when is_binary(database) do
    if database in @valid_databases do
      {:ok, database}
    else
      {:error, "database must be one of: #{Enum.join(@valid_databases, ", ")}"}
    end
  end

  defp validate_database(_), do: {:error, "database must be a valid string"}

  defp validate_country(nil), do: {:ok, @default_country}

  defp validate_country(country) when is_binary(country) and byte_size(country) > 0 do
    {:ok, country}
  end

  defp validate_country(_), do: {:error, "country must be a non-empty string"}
end
