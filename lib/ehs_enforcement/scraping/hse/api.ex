defmodule EhsEnforcement.Scraping.Hse.Api do
  @moduledoc """
  HTTP client for HSE's public registers (since 2026-11, #23).

  HSE retired its old ASP register pages in 2026. The registers are now Angular
  apps backed by JSON APIs:

  - convictions: `https://convictions.hse.gov.uk/api`
    (`GetCaseSearchResults`, `GetCaseById`, `GetBreachesByCaseId`, `GetLinkedCasesByCaseId`)
  - notices: `https://notices.hse.gov.uk/api`
    (`GetNotices`, `GetNoticeById`, `GetBreachesByNoticeNo`)

  Search results are 10 a page, newest first. Every request goes through
  `RateLimiter` (the configured pause) and is retried on rate limits, server
  errors and timeouts. Req's own user agent is sent: HSE's front door blocks
  some spoofed browser agents.

  Returns decoded JSON (Req decodes `application/json`). Tests stub the HTTP
  layer with `config :ehs_enforcement, :hse_req_plug, {Req.Test, __MODULE__}`.
  """

  require Logger

  alias EhsEnforcement.Scraping.RateLimiter

  @cases_api "https://convictions.hse.gov.uk/api"
  @notices_api "https://notices.hse.gov.uk/api"
  @cases_site "https://convictions.hse.gov.uk"
  @notices_site "https://notices.hse.gov.uk"

  @max_retries 3
  @retry_delay_ms 1000

  @case_search_blank ~w(defendant caseSummary caseNumber location localAuthority industry mainActivity fatality region)
  @notice_search_blank ~w(recipient noticesummary noticeno locationname dateissuedtype dateissuedfrom dateissuedto localauthority industry country mainactivity multiplesites fatality region)

  @typedoc "A decoded JSON body"
  @type json :: map() | list()

  @typedoc "The app's HSE case `database` option"
  @type database :: String.t()

  # ── Cases ──────────────────────────────────────────────────────────────

  @doc """
  The API `timeframe` for the app's `database` option: "convictions" is the
  current register (up to 1 year), "history" the 1–10 year one.
  """
  @spec timeframe(database()) :: {:ok, String.t()} | {:error, {:unsupported_database, term()}}
  def timeframe("convictions"), do: {:ok, "current"}
  def timeframe("history"), do: {:ok, "history"}
  def timeframe(other), do: {:error, {:unsupported_database, other}}

  @doc ~s|One page of case search results: `{:ok, %{"totalRows" => n, "caseData" => [...]}}`.|
  @spec case_search(pos_integer(), database(), keyword()) :: {:ok, map()} | {:error, term()}
  def case_search(page, database, opts \\ []) do
    with {:ok, timeframe} <- timeframe(database) do
      params =
        [{"timeframe", timeframe} | blank(@case_search_blank)] ++
          [{"page", page}, {"includeTotal", 1}]

      get(@cases_api <> "/GetCaseSearchResults?" <> URI.encode_query(params), opts)
    end
  end

  @spec case_by_id(String.t(), keyword()) :: {:ok, json()} | {:error, term()}
  def case_by_id(case_no, opts \\ []),
    do: get(@cases_api <> "/GetCaseById/" <> enc(case_no), opts)

  @spec case_breaches(String.t(), keyword()) :: {:ok, json()} | {:error, term()}
  def case_breaches(case_no, opts \\ []),
    do: get(@cases_api <> "/GetBreachesByCaseId/" <> enc(case_no), opts)

  @spec linked_cases(String.t(), keyword()) :: {:ok, json()} | {:error, term()}
  def linked_cases(case_no, opts \\ []),
    do: get(@cases_api <> "/GetLinkedCasesByCaseId/" <> enc(case_no), opts)

  @doc "The public page for a case."
  @spec case_url(String.t()) :: String.t()
  def case_url(case_no), do: @cases_site <> "/details/" <> enc(case_no)

  # ── Notices ────────────────────────────────────────────────────────────

  @doc """
  One page of notice search results: `{:ok, %{"totalRows" => n, "noticeData" => [...]}}`.
  `country` is "England", "Scotland" or "Wales"; "All" (or nil) leaves the filter empty.
  """
  @spec notice_search(pos_integer(), String.t() | nil, keyword()) ::
          {:ok, map()} | {:error, term()}
  def notice_search(page, country, opts \\ []) do
    country = if country in [nil, "", "All"], do: "", else: country

    params =
      [{"noticetype", "all"} | blank(@notice_search_blank)]
      |> List.keyreplace("country", 0, {"country", country})
      |> Kernel.++([{"page", page}, {"includeTotal", 1}])

    get(@notices_api <> "/GetNotices?" <> URI.encode_query(params), opts)
  end

  @spec notice_by_id(String.t(), keyword()) :: {:ok, json()} | {:error, term()}
  def notice_by_id(notice_no, opts \\ []),
    do: get(@notices_api <> "/GetNoticeById/" <> enc(notice_no), opts)

  @spec notice_breaches(String.t(), keyword()) :: {:ok, json()} | {:error, term()}
  def notice_breaches(notice_no, opts \\ []),
    do: get(@notices_api <> "/GetBreachesByNoticeNo/" <> enc(notice_no), opts)

  @doc "The public page for a notice."
  @spec notice_url(String.t()) :: String.t()
  def notice_url(notice_no), do: @notices_site <> "/details/" <> enc(notice_no)

  # ── Values ─────────────────────────────────────────────────────────────

  @doc "A field's value, with the API's `\"\"` and `null` both as nil, trimmed."
  @spec value(map(), String.t()) :: String.t() | nil
  def value(map, key) do
    case Map.get(map, key) do
      nil -> nil
      v when is_binary(v) -> if String.trim(v) == "", do: nil, else: String.trim(v)
      v -> to_string(v)
    end
  end

  @doc "A `dd/mm/yyyy` field as an ISO date string, or nil."
  @spec date(map(), String.t()) :: String.t() | nil
  def date(map, key) do
    case value(map, key) do
      nil -> nil
      v -> EhsEnforcement.Utility.iso_date(v)
    end
  end

  # ── HTTP ───────────────────────────────────────────────────────────────

  defp blank(keys), do: Enum.map(keys, &{&1, ""})

  defp enc(id), do: URI.encode(to_string(id), &URI.char_unreserved?/1)

  defp get(url, opts) do
    opts = Keyword.put_new(opts, :req_options, req_options())
    fetch_with_retry(url, @max_retries, opts)
  end

  defp req_options do
    case Application.get_env(:ehs_enforcement, :hse_req_plug) do
      nil -> []
      plug -> [plug: plug, retry: false]
    end
  end

  defp fetch_with_retry(url, retries, opts) do
    case RateLimiter.rate_limited_request(url, opts) do
      {:ok, body} when is_map(body) or is_list(body) ->
        {:ok, body}

      {:ok, body} ->
        Logger.warning("HSE API returned a non-JSON body for #{url}")
        {:error, {:unexpected_body, String.slice(to_string(body), 0, 200)}}

      {:error, reason} when retries > 0 ->
        if retryable?(reason) do
          Logger.warning("HSE API request failed (#{inspect(reason)}), retrying: #{url}")
          Process.sleep(retry_delay(reason, opts))
          fetch_with_retry(url, retries - 1, opts)
        else
          {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp retryable?({:http_error, status}), do: status == 429 or status >= 500
  defp retryable?({:network_timeout, _}), do: true
  defp retryable?(reason) when is_exception(reason), do: true
  defp retryable?(_), do: false

  defp retry_delay(reason, opts) do
    base = Keyword.get(opts, :retry_delay_ms, @retry_delay_ms)
    if reason == {:http_error, 429}, do: base * 3, else: base
  end
end
