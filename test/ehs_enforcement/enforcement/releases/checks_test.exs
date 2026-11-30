defmodule EhsEnforcement.Enforcement.Releases.ChecksTest do
  @moduledoc "The release check set, v1 (admin-production-split.md §4.4, step 2)."
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures
  import EhsEnforcement.ReleaseFixtures

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases.{Checks, Frozen, Published}

  alias EhsEnforcement.Enforcement.Releases.Checks.{
    Ai,
    Counts,
    Duplicates,
    Integrity,
    Regressions,
    ReviewQueues,
    Validity
  }

  defp run(check, items), do: check.run(Checks.context(items, test_actor()))

  defp level(check, items), do: check |> run(items) |> elem(0)

  setup do
    agency = agency()
    offender = offender()
    %{agency: agency, offender: offender, case_record: case_for(agency, offender)}
  end

  defp batch(ctx) do
    [
      item("agencies", ctx.agency),
      item("offenders", ctx.offender),
      item("cases", ctx.case_record)
    ]
  end

  describe "Published.with_published/1" do
    test "reads public, then puts the search_path back", ctx do
      publish_offender!(ctx.offender, %{name: "Published Name Ltd"})

      assert Published.with_published(fn ->
               Ash.get!(Enforcement.Offender, ctx.offender.id, actor: test_actor()).name
             end) == "Published Name Ltd"

      assert Ash.get!(Enforcement.Offender, ctx.offender.id, actor: test_actor()).name ==
               ctx.offender.name

      assert %{rows: [["workbench, extensions"]]} = Repo.query!("SHOW search_path")
    end
  end

  describe "counts" do
    setup ctx do
      others = for n <- 1..39, do: offender("Published Offender #{n} Ltd")
      for offender <- [ctx.offender | others], do: publish_offender!(offender)
      %{others: others}
    end

    test "passes with no deletes, and counts new and changed rows", ctx do
      {level, detail} = run(Counts, batch(ctx))

      assert level == :pass
      assert detail["offenders"]["changed"] == 1
      assert detail["cases"]["new"] == 1
    end

    test "warns above 1% of a published table deleted", ctx do
      # 1 of 40 published offenders is 2.5%.
      assert level(Counts, [item("offenders", hd(ctx.others), :delete)]) == :warn
    end

    test "blocks above 5% deleted", ctx do
      deletes = ctx.others |> Enum.take(3) |> Enum.map(&item("offenders", &1, :delete))
      assert level(Counts, deletes) == :block
    end

    test "doesn't count a delete of a row never published" do
      unpublished = offender("Never Published Ltd")
      {level, detail} = run(Counts, [item("offenders", unpublished, :delete)])

      assert level == :pass
      assert detail["offenders"]["deleted_unpublished"] == 1
    end
  end

  describe "validity" do
    test "passes valid rows", ctx do
      assert level(Validity, batch(ctx)) == :pass
    end

    test "blocks a case with no offender", ctx do
      row = ctx.case_record |> Frozen.freeze() |> Map.put("offender_id", nil)
      {level, detail} = run(Validity, [item_row("cases", row)])

      assert level == :block
      assert [%{"problems" => problems}] = detail["examples"]
      assert "offender_id missing" in problems
    end

    test "blocks a field that doesn't cast, or a nil required attribute", ctx do
      bad_fine = ctx.case_record |> Frozen.freeze() |> Map.put("offence_fine", "a lot")
      no_name = ctx.offender |> Frozen.freeze() |> Map.put("name", nil)

      {level, detail} =
        run(Validity, [item_row("cases", bad_fine), item_row("offenders", no_name)])

      assert level == :block
      assert detail["failures"] == 2
    end
  end

  describe "integrity" do
    setup ctx do
      legislation = legislation()
      offence = offence_for(%{case_id: ctx.case_record.id}, legislation)
      %{legislation: legislation, offence: offence}
    end

    test "passes when every parent is in the batch", ctx do
      items = batch(ctx) ++ [item("legislation", ctx.legislation), item("offences", ctx.offence)]
      assert level(Integrity, items) == :pass
    end

    test "passes when a parent is already published", ctx do
      publish_offender!(ctx.offender)
      items = [item("agencies", ctx.agency), item("cases", ctx.case_record)]

      assert level(Integrity, items) == :pass
    end

    test "blocks an orphan: a parent neither in the batch nor published", ctx do
      items = batch(ctx) ++ [item("offences", ctx.offence)]
      {level, detail} = run(Integrity, items)

      assert level == :block
      assert [%{"missing" => "legislation:" <> _}] = detail["orphan_examples"]
    end

    test "blocks a delete that strands a child", ctx do
      items = [
        item("agencies", ctx.agency),
        item("offenders", ctx.offender, :delete),
        item("cases", ctx.case_record)
      ]

      {level, detail} = run(Integrity, items)

      assert level == :block
      assert detail["stranded_children"] == 1
    end

    test "a merge passes: the published child is re-pointed in the batch", ctx do
      # Published: the case under ctx.offender. Then a merge moves it to the
      # kept offender, and ctx.offender is deleted.
      draft!() |> publish!()
      kept = offender("Kept Twin Ltd")
      moved = ctx.case_record |> Frozen.freeze() |> Map.put("offender_id", kept.id)

      items = [
        item("agencies", ctx.agency),
        item("offenders", kept),
        item("offenders", ctx.offender, :delete),
        item_row("cases", moved)
      ]

      assert {:pass, %{"stranded_children" => 0}} = run(Integrity, items)
    end
  end

  describe "duplicates" do
    test "passes with no duplicate group in the batch", ctx do
      assert level(Duplicates, batch(ctx)) == :pass
    end

    test "blocks a duplicate group that touches the batch", ctx do
      # Two notices with one regulator reference number (no unique index on it).
      [first, second] =
        for id <- ["ARC-N-1", "ARC-N-2"] do
          {:ok, notice} =
            Enforcement.create_notice(
              %{
                agency_id: ctx.agency.id,
                offender_id: ctx.offender.id,
                regulator_id: id,
                regulator_ref_number: "REF-1",
                offence_action_date: Date.utc_today()
              },
              actor: test_actor()
            )

          notice
        end

      {level, detail} = run(Duplicates, batch(ctx) ++ [item("notices", first)])

      assert level == :block
      assert [%{"table" => "notices", "ids" => ids}] = detail["examples"]
      assert Enum.sort(ids) == Enum.sort([first.id, second.id])
    end
  end

  describe "duplicates, offenders" do
    # A twin as normalisation drift made them: the same name, but a
    # normalized_name stored under an older rule ("ltd" vs "limited"), so the
    # unique index didn't stop it. Renamed in SQL, as the drift wrote it.
    defp twin_of!(name) do
      {:ok, twin} = Enforcement.create_offender(%{name: "Twin Placeholder"}, actor: test_actor())

      Repo.query!("UPDATE offenders SET name = $1 WHERE id = $2", [name, Ecto.UUID.dump!(twin.id)])

      twin
    end

    test "finds a same-name pair beyond the first 500 offenders", ctx do
      # 500 others first, so a cap of 500 rows would miss the pair.
      %Ash.BulkResult{status: :success} =
        Ash.bulk_create(
          for(i <- 1..500, do: %{name: "Filler #{i} Ltd"}),
          Enforcement.Offender,
          :create,
          actor: test_actor()
        )

      twin = twin_of!("  " <> String.upcase(ctx.offender.name))

      {level, detail} = run(Duplicates, batch(ctx))

      assert level == :block
      assert [%{"table" => "offenders", "ids" => ids}] = detail["examples"]
      assert Enum.sort(ids) == Enum.sort([ctx.offender.id, twin.id])
    end

    test "a same-name pair with no member in the batch passes", ctx do
      {:ok, other} = Enforcement.create_offender(%{name: "Elsewhere Ltd"}, actor: test_actor())
      twin_of!(other.name)

      assert level(Duplicates, batch(ctx)) == :pass
    end
  end

  describe "review queues" do
    test "passes with no unfinished review", ctx do
      assert level(ReviewQueues, batch(ctx)) == :pass
    end

    test "blocks a pending review on an offender a case in the batch names", ctx do
      review!(ctx.offender)
      items = [item("agencies", ctx.agency), item("cases", ctx.case_record)]

      assert level(ReviewQueues, items) == :block
    end

    test "passes a finished review", ctx do
      review = review!(ctx.offender)
      {:ok, _} = Enforcement.skip_match(review, actor: admin())

      assert level(ReviewQueues, batch(ctx)) == :pass
    end
  end

  describe "ai" do
    test "passes with no enrichment", ctx do
      assert level(Ai, batch(ctx)) == :pass
    end

    test "warns on an unvalidated enrichment, passes once validated", ctx do
      enrichment = enrichment!(ctx.case_record)
      assert level(Ai, batch(ctx)) == :warn

      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: "tester",
            section: :overall,
            rating: 4
          },
          actor: test_actor()
        )

      assert level(Ai, batch(ctx)) == :pass
    end
  end

  describe "regressions" do
    test "passes a new row and a change to an unwatched field", ctx do
      publish_offender!(ctx.offender, %{address: "An old address"})
      assert level(Regressions, batch(ctx)) == :pass
    end

    test "warns on a change to a watched field", ctx do
      publish_offender!(ctx.offender, %{name: "Old Name Ltd"})
      {level, detail} = run(Regressions, batch(ctx))

      assert level == :warn
      assert [%{"table" => "offenders", "fields" => ["name"]}] = detail["examples"]
    end
  end

  test "Checks.run/2 gives every check a result", ctx do
    results = Checks.run(batch(ctx), test_actor())

    assert Map.keys(results) |> Enum.sort() ==
             Enum.sort(Enum.map(Checks.checks(), & &1.name()))

    assert Enum.all?(results, fn {_, %{"result" => r}} -> r == "pass" end)
    assert Checks.version() == 3
  end

  defp review!(offender) do
    {:ok, review} =
      Enforcement.create_review(%{offender_id: offender.id, confidence_score: 0.8},
        actor: test_actor()
      )

    review
  end

  defp enrichment!(case_record) do
    {:ok, enrichment} =
      Enforcement.create_enrichment(
        %{case_id: case_record.id, layperson_summary: "A summary", model_version: "test"},
        actor: test_actor()
      )

    enrichment
  end
end
