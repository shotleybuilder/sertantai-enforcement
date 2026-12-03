defmodule EhsEnforcement.Enforcement.Releases.ChunksTest do
  @moduledoc "Reading a release a chunk at a time (#38, session 2026-12-02-release-streaming)."
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures
  import EhsEnforcement.ReleaseFixtures

  require Ash.Query

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Chunks, Frozen}

  setup do
    agency = agency()
    offender = offender()
    cases = cases!(agency, offender, 5)
    %{agency: agency, offender: offender, cases: cases}
  end

  defp offender_query do
    Enforcement.Offender |> Ash.Query.for_read(:read, %{}, actor: test_actor())
  end

  test "every row once, in key order, across chunk boundaries", %{cases: cases} do
    for size <- [1, 2, 5, 6] do
      chunks =
        Enforcement.Case
        |> Ash.Query.for_read(:read, %{}, actor: test_actor())
        |> Chunks.stream(:id, size)
        |> Enum.to_list()

      ids = Enum.concat(chunks)
      assert Enum.map(ids, & &1.id) == cases |> Enum.map(& &1.id) |> Enum.sort()
      assert Enum.all?(chunks, &(length(&1) <= size))
    end
  end

  test "a query with no rows is no chunks" do
    assert offender_query()
           |> Ash.Query.filter(name == "nobody")
           |> Chunks.stream()
           |> Enum.to_list() == []
  end

  test "a release's items stream per table by row_id, and the stored hash matches them", ctx do
    release = draft!()
    items = items!(release)

    streamed =
      Releases.stream_items(release, "cases", test_actor()) |> Enum.concat()

    assert Enum.map(streamed, & &1.row_id) ==
             Enum.sort(for c <- ctx.cases, do: c.id)

    # The draft hashed keys gathered chunk by chunk; the same items hashed whole agree.
    assert release.items_hash == Frozen.items_hash(items)
    assert Releases.verify_hash(release, test_actor()) == :ok
  end

  test "verify_hash finds a tampered item in a later chunk", ctx do
    release = draft!()
    last = ctx.cases |> Enum.map(& &1.id) |> Enum.max()
    item = item_for(release, "cases", last)

    Repo.query!(
      ~s(UPDATE release_items SET row = row || '{"offence_result": "x"}' WHERE id = $1),
      [
        Ecto.UUID.dump!(item.id)
      ]
    )

    assert {:error, "1 item(s) no longer match their hash"} =
             Releases.verify_hash(release, test_actor())
  end
end
