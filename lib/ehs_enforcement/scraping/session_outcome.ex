defmodule EhsEnforcement.Scraping.SessionOutcome do
  @moduledoc """
  When a scrape session counts as failed (#67).

  A session fails only when the whole run failed:

  - it is already `:failed` (the agency couldn't read its source), or
  - it has errors and not one good row: nothing created, updated or recognised
    as already known.

  Otherwise it completes, and any row errors are logged as a warning and left
  in `errors_count`. `ScheduledScrapes.summarise/2` turns a `:failed` session
  into a job error, so Oban retries only runs that really failed, not a quiet
  week with one bad row.
  """

  require Logger

  @type session :: %{
          optional(:agency) => atom(),
          optional(:status) => atom(),
          optional(:errors_count) => non_neg_integer() | nil,
          optional(:cases_created) => non_neg_integer() | nil,
          optional(:cases_updated) => non_neg_integer() | nil,
          optional(:cases_exist_total) => non_neg_integer() | nil
        }

  @doc "True when the run failed: already `:failed`, or errors and no good row."
  @spec failed?(session()) :: boolean()
  def failed?(session) do
    Map.get(session, :status) == :failed or
      (count(session, :errors_count) > 0 and good_rows(session) == 0)
  end

  @doc """
  The session's final status, `:failed` or `:completed`. A completed run with
  row errors logs a warning.
  """
  @spec final_status(session()) :: :failed | :completed
  def final_status(session) do
    if failed?(session) do
      :failed
    else
      warn_row_errors(session, count(session, :errors_count))
      :completed
    end
  end

  defp warn_row_errors(_session, 0), do: :ok

  defp warn_row_errors(session, errors) do
    agency = session |> Map.get(:agency, :scrape) |> to_string() |> String.upcase()
    noun = if errors == 1, do: "row error", else: "row errors"

    Logger.warning(
      "#{agency}: completed with #{errors} #{noun} (#{good_rows(session)} good rows)"
    )
  end

  defp good_rows(session) do
    count(session, :cases_created) + count(session, :cases_updated) +
      count(session, :cases_exist_total)
  end

  defp count(session, key), do: Map.get(session, key) || 0
end
