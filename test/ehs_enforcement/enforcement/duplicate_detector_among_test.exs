defmodule EhsEnforcement.Enforcement.DuplicateDetectorAmongTest do
  @moduledoc """
  The batch-scoped duplicate finders give the same groups as the whole-table
  ones filtered to the batch (#38, session 2026-12-02-release-streaming).
  """
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.DuplicateDetector

  # The groups that touch `batch`, as sorted id lists, from the whole-table finder.
  defp touching(finder, batch) do
    {:ok, groups} = apply(DuplicateDetector, finder, [test_actor()])
    normalise(groups, batch)
  end

  defp among(finder, batch) do
    {:ok, groups} = apply(DuplicateDetector, finder, [batch, test_actor()])
    normalise(groups, batch)
  end

  defp normalise(groups, batch) do
    groups
    |> Enum.map(fn group -> group |> Enum.map(& &1.id) |> Enum.sort() end)
    |> Enum.filter(fn ids -> Enum.any?(ids, &(&1 in batch)) end)
    |> Enum.sort()
  end

  # The create actions trim regulator_id, so a padded copy (the duplicate the
  # finders look for) is set directly.
  defp pad!(table, record, value) do
    Repo.query!("UPDATE #{table} SET regulator_id = $1 WHERE id = $2", [
      value,
      Ecto.UUID.dump!(record.id)
    ])
  end

  defp notice!(agency, offender, regulator_id, ref) do
    {:ok, notice} =
      Enforcement.create_notice(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: regulator_id,
          regulator_ref_number: ref,
          offence_action_date: ~D[2024-01-01]
        },
        actor: test_actor()
      )

    notice
  end

  test "cases: the same agency and trimmed regulator_id" do
    hse = agency()
    ea = agency(:ea)
    offender = offender()

    a = case_for(hse, offender, "C-1")
    b = case_for(hse, offender, "C-1b")
    pad!("cases", b, " C-1 ")
    _other_agency = case_for(ea, offender, "C-1")
    c = case_for(hse, offender, "C-2")
    d = case_for(hse, offender, "C-2b")
    pad!("cases", d, "C-2 ")
    lone = case_for(hse, offender, "C-3")

    for batch <- [[a.id], [b.id, lone.id], [c.id], [lone.id], [a.id, d.id]] do
      assert among(:find_duplicate_cases_among, batch) ==
               touching(:find_duplicate_cases, batch)
    end

    assert [[_, _]] = among(:find_duplicate_cases_among, [a.id])
  end

  test "notices: regulator_id or ref number, with overlaps removed as before" do
    hse = agency()
    offender = offender()

    # n1/n2 share a regulator_id (trimmed); n2/n3/n4 share a ref number, so
    # the two groups overlap on n2 and the larger one wins.
    n1 = notice!(hse, offender, "N-1", nil)
    n2 = notice!(hse, offender, "N-1b", "REF-9")
    pad!("notices", n2, " N-1")
    n3 = notice!(hse, offender, "N-3", "REF-9")
    n4 = notice!(hse, offender, "N-4", " REF-9 ")
    n5 = notice!(hse, offender, "N-5", "REF-5")
    n6 = notice!(hse, offender, "N-6", "REF-5")
    lone = notice!(hse, offender, "N-7", "")

    for batch <- [[n1.id], [n2.id], [n3.id], [n5.id, lone.id], [lone.id], [n1.id, n6.id, n4.id]] do
      assert among(:find_duplicate_notices_among, batch) ==
               touching(:find_duplicate_notices, batch)
    end
  end
end
