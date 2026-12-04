defmodule EhsEnforcement.Maintenance.LegacyNoticesTest do
  use EhsEnforcement.DataCase, async: true

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement.Notice
  alias EhsEnforcement.Maintenance.LegacyNotices

  @columns "id, airtable_id, regulator_id, agency_id, offender_id, offence_action_type, notice_date, legal_section, regulator_event_reference, url, notice_body, last_synced_at"

  defp copy(rows) do
    lines = Enum.map(rows, &Enum.join(&1, "\t"))

    Enum.join(
      ["SET x;", "COPY public.notices (#{@columns}) FROM stdin;" | lines] ++ ["\\.", ""],
      "\n"
    )
  end

  defp row(regulator_id, agency_id, offender_id, opts \\ []) do
    [
      Ecto.UUID.generate(),
      "\\N",
      regulator_id,
      agency_id,
      offender_id,
      Keyword.get(opts, :type, "Improvement Notice"),
      Keyword.get(opts, :date, "2025-03-01"),
      "\\N",
      "\\N",
      Keyword.get(opts, :url, "https://example.test/n"),
      "line one\\nline\\ttwo \\\\ end",
      "2025-08-11 10:00:00.123"
    ]
  end

  describe "read_copy/1" do
    test "parses columns, escapes and nulls" do
      [parsed] = LegacyNotices.read_copy(copy([row("R1", "a", "o")]))

      assert parsed["regulator_id"] == "R1"
      assert parsed["airtable_id"] == nil
      assert parsed["notice_body"] == "line one\nline\ttwo \\ end"
    end
  end

  describe "classify/3" do
    test "new, junk, in dev and conflicts" do
      dev = %{
        {"hse", "SAME"} => %{
          "notice_date" => "2025-03-01",
          "legal_section" => nil,
          "regulator_event_reference" => nil
        },
        {"ea", "DIFF"} => %{
          "notice_date" => "2020-01-01",
          "legal_section" => nil,
          "regulator_event_reference" => nil
        }
      }

      rows =
        LegacyNotices.read_copy(
          copy([
            row("NEW", "ea", "o"),
            row("JUNK", "hse", "o", type: "Enforcement Notice", url: "\\N"),
            row("SAME", "hse", "o"),
            row("DIFF", "ea", "o")
          ])
        )

      classes = LegacyNotices.classify(rows, dev, "hse")

      assert Enum.map(classes.new, & &1["regulator_id"]) == ["NEW"]
      assert Enum.map(classes.junk, & &1["regulator_id"]) == ["JUNK"]
      assert Enum.map(classes.in_dev, & &1["regulator_id"]) == ["SAME", "DIFF"]
      assert [{%{"regulator_id" => "DIFF"}, _dev}] = classes.conflicts
    end
  end

  describe "create/4" do
    test "creates new notices, resolves a missing offender once, and a rerun adds none" do
      agency = agency(:hse)
      known = offender("Known Ltd")
      gone = Ecto.UUID.generate()

      rows =
        LegacyNotices.read_copy(
          copy([
            row("L1", agency.id, known.id),
            row("L2", agency.id, gone),
            row("L3", agency.id, gone)
          ])
        )

      legacy_offenders = %{gone => %{"id" => gone, "name" => "Gone Ltd", "postcode" => "LS1 1AA"}}
      dev_offenders = MapSet.new([known.id])

      classes = LegacyNotices.classify(rows, LegacyNotices.dev_keys(test_actor()), agency.id)
      assert LegacyNotices.missing_offenders(classes.new, dev_offenders) == [gone]

      assert {:ok, %{notices: 3, offenders_resolved: 1}} =
               LegacyNotices.create(classes.new, legacy_offenders, dev_offenders, test_actor())

      notices = Ash.read!(Notice, actor: test_actor(), load: [:offender])
      by_id = Map.new(notices, &{&1.regulator_id, &1})

      assert by_id["L1"].offender_id == known.id
      assert by_id["L2"].offender.name =~ "Gone"
      assert by_id["L2"].offender_id == by_id["L3"].offender_id
      assert by_id["L1"].agency_id == agency.id
      assert by_id["L1"].notice_date == ~D[2025-03-01]
      assert %DateTime{} = by_id["L1"].last_synced_at

      rerun = LegacyNotices.classify(rows, LegacyNotices.dev_keys(test_actor()), agency.id)
      assert rerun.new == []
      assert length(rerun.in_dev) == 3
    end
  end
end
