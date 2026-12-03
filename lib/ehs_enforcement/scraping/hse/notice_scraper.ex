defmodule EhsEnforcement.Scraping.Hse.NoticeScraper do
  @moduledoc """
  HSE notice scraper module.

  Reads HSE's public register of enforcement notices through its JSON API
  (`Scraping.Hse.Api`; the old ASP register host was retired in 2026, #23). Every
  request goes through the rate limiter.

  - `get_hse_notices/2`: one page of notices (10 a page, newest first), optionally
    for one country;
  - `get_notice_details/1`: the description, activity, result and compliance dates;
  - `get_notice_breaches/1`: the legislation breached.
  """

  require Logger

  alias EhsEnforcement.Scraping.Hse.Api

  @doc """
  One page of notices as maps, or {:error, reason}. `country` is "England",
  "Scotland", "Wales" or "All".
  """
  def get_hse_notices(page_number: page_number, country: country),
    do: get_hse_notices([page_number: page_number, country: country], [])

  def get_hse_notices([page_number: page_number, country: country], opts) do
    Logger.debug("Fetching HSE notices for #{country}, page #{page_number}")

    case Api.notice_search(page_number, country, api_opts(opts)) do
      {:ok, body} ->
        parse_notices(body, country)

      {:error, reason} ->
        Logger.error(
          "Failed to fetch HSE notices for #{country}, page #{page_number}: #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  @doc "A notice's details as a map; %{} on error, so the pipeline carries on."
  def get_notice_details(notice, opts \\ [])

  def get_notice_details(%{notice_number: notice_number}, opts),
    do: get_notice_details(notice_number, opts)

  def get_notice_details(notice_number, opts) do
    Logger.debug("Fetching details for HSE notice #{notice_number}")

    case Api.notice_by_id(notice_number, api_opts(opts)) do
      {:ok, %{} = detail} ->
        notice_details_from(detail)

      {:ok, _} ->
        %{}

      {:error, reason} ->
        Logger.warning("Failed to fetch details for notice #{notice_number}: #{inspect(reason)}")
        %{}
    end
  end

  @doc "A notice's breaches: %{offence_breaches: [text]}; an empty list on error."
  def get_notice_breaches(notice, opts \\ [])

  def get_notice_breaches(%{notice_number: notice_number}, opts),
    do: get_notice_breaches(notice_number, opts)

  def get_notice_breaches(notice_number, opts) do
    Logger.debug("Fetching breaches for HSE notice #{notice_number}")

    case Api.notice_breaches(notice_number, api_opts(opts)) do
      {:ok, breaches} ->
        breaches_from(breaches)

      {:error, reason} ->
        Logger.warning("Failed to fetch breaches for notice #{notice_number}: #{inspect(reason)}")
        %{offence_breaches: []}
    end
  end

  @doc "The notice-details map from a `GetNoticeById` body. Public for the tests."
  @spec notice_details_from(map()) :: map()
  def notice_details_from(detail) do
    %{
      offence_description: Api.value(detail, "noticeSummary"),
      offender_main_activity: Api.value(detail, "mainActivity"),
      offender_industry: Api.value(detail, "industry"),
      offence_result: Api.value(detail, "noticeResultDesc"),
      offence_compliance_date: Api.date(detail, "complianceDate"),
      offence_revised_compliance_date: Api.date(detail, "revComplianceDate")
    }
    |> Map.reject(fn {_k, v} -> is_nil(v) end)
  end

  @doc """
  The breaches map from a `GetBreachesByNoticeNo` body: %{offence_breaches: [text]},
  in breach order; an empty list for anything but a list.
  """
  @spec breaches_from(term()) :: %{offence_breaches: [String.t()]}
  def breaches_from(breaches) when is_list(breaches) do
    texts =
      breaches
      |> Enum.sort_by(&(Api.value(&1, "breachNo") || ""))
      |> Enum.map(&Api.value(&1, "actOrRegulation"))
      |> Enum.reject(&is_nil/1)

    %{offence_breaches: texts}
  end

  def breaches_from(_breaches), do: %{offence_breaches: []}

  @doc """
  The search row's fields from a `GetNoticeById` body, for a notice known only
  by its detail (the raw-store loader). The detail's `noticeIssuedDate` is the
  search row's `offenceDate`, and its `country` replaces the search's country
  filter.
  """
  @spec basic_from_detail(map()) :: map()
  def basic_from_detail(detail) do
    %{
      regulator_id: Api.value(detail, "noticeNo"),
      offender_name: Api.value(detail, "recipient"),
      offence_action_type: Api.value(detail, "noticeTypeDesc"),
      offence_action_date: Api.date(detail, "noticeIssuedDate"),
      offender_local_authority: Api.value(detail, "laDesc"),
      offender_sic: Api.value(detail, "mainActivity"),
      offender_country: Api.value(detail, "country")
    }
  end

  defp api_opts(opts), do: Keyword.take(opts, [:actor, :config, :req_options, :retry_delay_ms])

  defp parse_notices(%{"noticeData" => rows}, country) when is_list(rows) do
    for row <- rows, Api.value(row, "noticeNo") do
      %{
        regulator_id: Api.value(row, "noticeNo"),
        offender_name: Api.value(row, "defendant"),
        offence_action_type: Api.value(row, "noticeType"),
        offence_action_date: Api.date(row, "offenceDate"),
        offender_local_authority: Api.value(row, "localAuthority"),
        offender_sic: Api.value(row, "mainActivity"),
        offender_country: country
      }
    end
  end

  defp parse_notices(body, _country), do: {:error, {:unexpected_body, inspect(body, limit: 5)}}
end
