defmodule EhsEnforcement.Enforcement.Releases.MemoryTest do
  @moduledoc """
  Each release phase's peak memory at about dev's size (#38, session
  2026-12-02-release-streaming). Seeds `RELEASE_MEMORY_ROWS` rows (default
  87,000: offenders, cases and notices in dev's proportions), then drafts,
  checks and publishes a first full release, sampling `:erlang.memory(:total)`.

  Slow and memory-hungry, so excluded by default:

      mix test --only memory test/ehs_enforcement/enforcement/releases/memory_test.exs
  """
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ReleaseFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases

  @moduletag :memory
  @moduletag timeout: :infinity
  @moduletag ownership_timeout: :timer.minutes(30)
  @moduletag :capture_log

  # A phase's peak, above the VM's total before it, must stay under this.
  @limit_mb 512

  @body String.duplicate("The duty holder failed to ensure the safety of workers. ", 12)

  test "draft, checks and publish each stay under the limit" do
    total = String.to_integer(System.get_env("RELEASE_MEMORY_ROWS") || "87000")

    {offenders, cases, notices} =
      {div(total * 38, 100), div(total * 8, 100), div(total * 54, 100)}

    seed!(offenders, cases, notices)
    IO.puts("\nseeded #{offenders} offenders, #{cases} cases, #{notices} notices")

    {release, draft} = measure("draft", fn -> draft!() end)
    {release, checks} = measure("checks", fn -> checked!(release) end)
    {_published, publish} = measure("publish", fn -> publish_ok!(release) end)

    for {phase, mb} <- [draft: draft, checks: checks, publish: publish] do
      assert mb <= @limit_mb, "#{phase} peaked #{mb} MB above its start (limit #{@limit_mb})"
    end
  end

  defp checked!(release) do
    {:ok, release} = Releases.run_checks(release, test_actor())

    case release.status do
      :approved -> release
      :awaiting_approval -> elem(Releases.approve(release, admin()), 1)
    end
  end

  defp publish_ok!(release) do
    {:ok, published} = Releases.publish(release, test_actor())
    published
  end

  # ── Seeding ──────────────────────────────────────────────────────────────

  defp seed!(n_offenders, n_cases, n_notices) do
    {:ok, agency} =
      Enforcement.create_agency(%{code: :hse, name: "Agency hse"}, actor: test_actor())

    offender_ids =
      1..n_offenders
      |> Stream.map(
        &%{
          name: "Memory Test Offender #{&1} Ltd",
          local_authority: "Leeds",
          address: "#{&1} Example Street, Leeds",
          postcode: "LS1 1AA",
          industry: "Construction"
        }
      )
      |> bulk!(Enforcement.Offender)

    ids = List.to_tuple(offender_ids)
    pick = fn i -> elem(ids, rem(i, tuple_size(ids))) end

    1..n_cases
    |> Stream.map(
      &%{
        agency_id: agency.id,
        offender_id: pick.(&1),
        regulator_id: "MEM-C-#{&1}",
        offence_fine: Decimal.new("1000.00"),
        offence_action_date: ~D[2024-01-01],
        offence_breaches: @body
      }
    )
    |> bulk!(Enforcement.Case)

    1..n_notices
    |> Stream.map(
      &%{
        agency_id: agency.id,
        offender_id: pick.(&1 * 7),
        regulator_id: "MEM-N-#{&1}",
        offence_action_date: ~D[2024-01-01],
        offence_action_type: "Improvement Notice",
        notice_body: @body
      }
    )
    |> bulk!(Enforcement.Notice)

    :ok
  end

  defp bulk!(inputs, resource) do
    %Ash.BulkResult{status: :success, records: records} =
      Ash.bulk_create(inputs, resource, :create,
        actor: test_actor(),
        # A notice's create reads per row; 1,000 at once passes the 15 s query timeout.
        batch_size: 200,
        return_records?: true,
        return_errors?: true,
        stop_on_error?: true,
        notify?: false,
        select: [:id]
      )

    Enum.map(records, & &1.id)
  end

  # ── Measuring ────────────────────────────────────────────────────────────

  defp measure(phase, fun) do
    collect_all()
    start = :erlang.memory(:total)
    sampler = spawn_link(fn -> sample(start) end)
    {micros, result} = :timer.tc(fun)
    send(sampler, {:stop, self()})
    peak = receive do: ({:peak, peak} -> peak)

    mb = div(peak - start, 1_048_576)

    IO.puts(
      "#{phase}: peak #{div(peak, 1_048_576)} MB total, +#{mb} MB over its start, #{div(micros, 1_000)} ms"
    )

    {result, mb}
  end

  defp sample(peak) do
    receive do
      {:stop, from} -> send(from, {:peak, max(peak, :erlang.memory(:total))})
    after
      20 -> sample(max(peak, :erlang.memory(:total)))
    end
  end

  defp collect_all, do: Enum.each(Process.list(), &:erlang.garbage_collect/1)
end
