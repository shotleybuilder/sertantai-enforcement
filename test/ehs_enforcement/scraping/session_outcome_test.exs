defmodule EhsEnforcement.Scraping.SessionOutcomeTest do
  @moduledoc """
  A scrape session fails only when the whole run failed, so one bad row in a
  quiet run doesn't fail the job and make Oban re-scrape the source (#67).
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias EhsEnforcement.Scraping.SessionOutcome

  defp session(attrs) do
    Map.merge(
      %{
        agency: :fra,
        status: :running,
        cases_created: 0,
        cases_updated: 0,
        cases_exist_total: 0,
        errors_count: 0
      },
      Map.new(attrs)
    )
  end

  test "one error, only known rows: completed, and the error is logged" do
    s = session(cases_exist_total: 12, errors_count: 1)

    log = capture_log(fn -> assert SessionOutcome.final_status(s) == :completed end)
    assert log =~ "completed with 1 row error"
    refute SessionOutcome.failed?(s)
  end

  test "errors and something new: completed" do
    assert SessionOutcome.final_status(session(cases_created: 1, errors_count: 3)) ==
             :completed
  end

  test "errors and nothing good: failed" do
    s = session(errors_count: 2)
    assert SessionOutcome.failed?(s)
    assert SessionOutcome.final_status(s) == :failed
  end

  test "a session already :failed stays failed" do
    s = session(status: :failed, cases_exist_total: 5)
    assert SessionOutcome.failed?(s)
    assert SessionOutcome.final_status(s) == :failed
  end

  test "no rows and no errors: completed" do
    assert SessionOutcome.final_status(session([])) == :completed
  end

  test "nil counters count as 0" do
    s = %{status: :running, errors_count: 1, cases_created: nil, cases_exist_total: nil}
    assert SessionOutcome.failed?(s)
    assert SessionOutcome.final_status(%{s | errors_count: nil}) == :completed
  end
end
