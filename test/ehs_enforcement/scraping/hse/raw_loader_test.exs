defmodule EhsEnforcement.Scraping.Hse.RawLoaderTest do
  use EhsEnforcement.DataCase

  require Ash.Query

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.{Case, Notice, Offence}
  alias EhsEnforcement.HseRawStore
  alias EhsEnforcement.Scraping.Hse.{NoticeProcessor, RawLoader}
  alias EhsEnforcement.Scraping.RawStoreCursor

  # Companies House has no key in test, and the matcher logs new legislation
  @moduletag :capture_log
  @moduletag :tmp_dir

  setup do
    {:ok, agency} =
      Enforcement.create_agency(
        %{name: "Health and Safety Executive", code: :hse, base_url: "https://hse.gov.uk"},
        actor: test_actor()
      )

    %{agency: agency}
  end

  defp hse_cases, do: Case |> Ash.read!(actor: test_actor())
  defp hse_notices, do: Notice |> Ash.read!(actor: test_actor())

  defp cursor do
    RawStoreCursor |> Ash.Query.filter(name == "hse") |> Ash.read_one!(actor: test_actor())
  end

  defp case_by_id(id) do
    Case
    |> Ash.Query.filter(regulator_id == ^id)
    |> Ash.Query.load(:offender)
    |> Ash.read_one!(actor: test_actor())
  end

  defp hse_case_by_id(agency, id) do
    Case
    |> Ash.Query.filter(regulator_id == ^id and agency_id == ^agency.id)
    |> Ash.read_one!(actor: test_actor())
  end

  defp offence_ids(case_record) do
    Offence
    |> Ash.Query.filter(case_id == ^case_record.id)
    |> Ash.read!(actor: test_actor())
    |> Enum.map(& &1.id)
    |> Enum.sort()
  end

  defp notice_by_id(id) do
    Notice
    |> Ash.Query.filter(regulator_id == ^id)
    |> Ash.Query.load(:offender)
    |> Ash.read_one!(actor: test_actor())
  end

  describe "a case" do
    test "is created from its folder, with its offences and related cases", %{tmp_dir: store} do
      HseRawStore.put_search(store, "cases-current", 1)
      HseRawStore.put_case(store)

      assert {:ok, summary} = RawLoader.run(store, test_actor())
      assert %{lines: 4, cases: 1, notices: 0, created: 1, updated: 0, errors: 0} = summary

      c = case_by_id("4900001")
      assert c.offender.name == "Example Builders Ltd"
      assert c.offence_action_date == ~D[2025-01-14]
      assert Decimal.equal?(c.offence_fine, Decimal.new("27300.00"))
      assert Decimal.equal?(c.offence_costs, Decimal.new("1250.50"))
      assert c.related_cases == "HSE_4900002"
      assert c.regulator_url =~ "4900001"

      offences =
        Offence |> Ash.Query.filter(case_id == ^c.id) |> Ash.read!(actor: test_actor())

      assert offences != []
    end

    test "a changed case file updates the case, not a second one", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      {:ok, _} = RawLoader.run(store, test_actor())

      detail = Map.put(HseRawStore.fixture("case_detail.json"), "totalFine", "30000.00")
      HseRawStore.put(store, "case", "4900001", detail, "changed")

      assert {:ok, %{lines: 1, cases: 1, created: 0, updated: 1, errors: 0}} =
               RawLoader.run(store, test_actor())

      assert [c] = hse_cases()
      assert Decimal.equal?(c.offence_fine, Decimal.new("30000.00"))
    end
  end

  describe "a changed case whose ID an EA case shares (#41)" do
    setup do
      ea = EhsEnforcement.ArchivalFixtures.agency(:ea)
      offender = EhsEnforcement.ArchivalFixtures.offender("EA Shared Id Ltd")
      ea_case = EhsEnforcement.ArchivalFixtures.case_for(ea, offender, "4900001")
      %{ea_case: ea_case}
    end

    test "updates the HSE case only, leaves its offences, and counts one update",
         %{tmp_dir: store, agency: hse, ea_case: ea_case} do
      HseRawStore.put_case(store)
      assert {:ok, %{created: 1, errors: 0}} = RawLoader.run(store, test_actor())

      hse_case = hse_case_by_id(hse, "4900001")
      offences_before = offence_ids(hse_case)
      assert offences_before != []

      detail = Map.put(HseRawStore.fixture("case_detail.json"), "totalFine", "30000.00")
      HseRawStore.put(store, "case", "4900001", detail, "changed")

      assert {:ok, %{cases: 1, created: 0, updated: 1, errors: 0}} =
               RawLoader.run(store, test_actor())

      updated = hse_case_by_id(hse, "4900001")
      assert updated.id == hse_case.id
      assert Decimal.equal?(updated.offence_fine, Decimal.new("30000.00"))
      assert offence_ids(updated) == offences_before

      ea_after = Ash.get!(Case, ea_case.id, actor: test_actor())
      assert Decimal.equal?(ea_after.offence_fine, ea_case.offence_fine)
      assert ea_after.updated_at == ea_case.updated_at
    end
  end

  describe "a body for an archived case (#41)" do
    test "is counted as returned and left archived, not as an update",
         %{tmp_dir: store, agency: hse} do
      # An archived HSE case still holds the unique key, but reads hide it
      offender = EhsEnforcement.ArchivalFixtures.offender("Archived Case Ltd")
      archived = EhsEnforcement.ArchivalFixtures.case_for(hse, offender, "4900001")
      EhsEnforcement.ArchivalFixtures.archive!(archived)

      HseRawStore.put_case(store)

      assert {:ok, %{cases: 1, created: 0, updated: 0, returned: 1, errors: 0}} =
               RawLoader.run(store, test_actor())

      assert is_nil(hse_case_by_id(hse, "4900001"))
    end
  end

  describe "a notice" do
    test "is created from its detail and breaches", %{tmp_dir: store} do
      HseRawStore.put_notice(store)

      assert {:ok, %{lines: 2, notices: 1, created: 1, errors: 0}} =
               RawLoader.run(store, test_actor())

      n = notice_by_id("316288634")
      assert n.offender.name == "Example Recipient 1 Ltd"
      assert n.offence_action_type == "Improvement Notice"
      assert n.offence_action_date == ~D[2026-10-23]
      assert n.compliance_date == ~D[2026-12-18]
      assert n.notice_body =~ "asbestos"
      assert n.offence_breaches =~ "Section 2, Sub Section 1; "
      assert n.url =~ "316288634"
    end

    test "a changed notice file updates the notice", %{tmp_dir: store} do
      HseRawStore.put_notice(store)
      {:ok, _} = RawLoader.run(store, test_actor())

      detail = Map.put(HseRawStore.fixture("notice_detail.json"), "noticeSummary", "Revised")
      HseRawStore.put(store, "notice", "316288634", detail, "changed")

      assert {:ok, %{notices: 1, created: 0, updated: 1, errors: 0}} =
               RawLoader.run(store, test_actor())

      assert [n] = hse_notices()
      assert n.notice_body == "Revised"
    end

    test "a notice already in the database is updated, not an error", %{tmp_dir: store} do
      notice =
        HseRawStore.fixture("notice_detail.json")
        |> EhsEnforcement.Scraping.Hse.NoticeScraper.basic_from_detail()
        |> Map.put(:offence_description, "From the live scraper")

      {:ok, processed} = NoticeProcessor.process_enriched(notice, test_actor())
      {:ok, :created, _} = NoticeProcessor.upsert_notice_from_processed(processed, test_actor())

      HseRawStore.put_notice(store)

      assert {:ok, %{created: 0, updated: 1, errors: 0}} = RawLoader.run(store, test_actor())
      assert [n] = hse_notices()
      assert n.notice_body =~ "asbestos"
    end
  end

  describe "the cursor" do
    test "moves past what was read; a second run reads nothing", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      HseRawStore.put_notice(store)
      size = File.stat!(Path.join(store, "index.jsonl")).size

      assert {:ok, %{lines: 5, offset: ^size}} = RawLoader.run(store, test_actor())
      assert %{byte_offset: ^size, lines_read: 5} = cursor()

      assert {:ok, %{lines: 0, cases: 0, notices: 0}} = RawLoader.run(store, test_actor())
      assert length(hse_cases()) == 1
      assert length(hse_notices()) == 1
    end

    test "stops at max_lines and carries on next run", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      HseRawStore.put_notice(store)

      assert {:ok, %{lines: 3, cases: 1, notices: 0}} =
               RawLoader.run(store, test_actor(), max_lines: 3)

      assert {:ok, %{lines: 2, cases: 0, notices: 1}} = RawLoader.run(store, test_actor())
    end

    test "a reset re-reads everything with no duplicates", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      HseRawStore.put_notice(store)
      {:ok, _} = RawLoader.run(store, test_actor())

      assert :ok = RawLoader.reset(test_actor())
      assert %{byte_offset: 0} = cursor()

      assert {:ok, %{lines: 5, created: 0, updated: 2, errors: 0}} =
               RawLoader.run(store, test_actor())

      assert length(hse_cases()) == 1
      assert length(hse_notices()) == 1
    end

    test "a record that fails is counted and passed", %{tmp_dir: store} do
      File.mkdir_p!(Path.join(store, "cases/1"))
      File.write!(Path.join(store, "cases/1/case.json.gz"), "not gzip")

      File.write!(
        Path.join(store, "index.jsonl"),
        ~s({"kind":"case","id":"1","path":"cases/1/case.json.gz"}\n)
      )

      HseRawStore.put_notice(store)

      assert {:ok, %{cases: 1, notices: 1, created: 1, errors: 1}} =
               RawLoader.run(store, test_actor())

      assert {:ok, %{lines: 0}} = RawLoader.run(store, test_actor())
    end
  end

  describe "a withdrawn record" do
    test "a null case or notice body is counted as withdrawn, not logged as an error",
         %{tmp_dir: store} do
      HseRawStore.put(store, "case", "4837287", nil)
      HseRawStore.put(store, "case_breaches", "4837287", [])
      HseRawStore.put(store, "case_linked", "4837287", [])
      HseRawStore.put(store, "notice", "316000001", nil)
      HseRawStore.put(store, "notice_breaches", "316000001", [])

      log =
        ExUnit.CaptureLog.capture_log([level: :error], fn ->
          assert {:ok, %{cases: 1, notices: 1, withdrawn: 2, errors: 0}} =
                   RawLoader.run(store, test_actor())
        end)

      refute log =~ "failed"
      assert hse_cases() == []
      assert hse_notices() == []
    end

    test "archives the held case and its offences", %{tmp_dir: store} do
      id = HseRawStore.put_case(store)
      assert {:ok, %{created: 1}} = RawLoader.run(store, test_actor())
      held = case_by_id(id)
      assert offence_ids(held) != []

      withdraw(store, "case", id)

      assert {:ok, %{cases: 1, withdrawn: 1, archived: 1, errors: 0}} =
               RawLoader.run(store, test_actor())

      assert is_nil(case_by_id(id))
      assert offence_ids(held) == []
      assert archived?(Case, held.id)
    end

    test "archives the held notice", %{tmp_dir: store} do
      id = HseRawStore.put_notice(store)
      assert {:ok, %{errors: 0}} = RawLoader.run(store, test_actor())
      held = notice_by_id(id)
      assert held

      HseRawStore.put(store, "notice", id, nil, "changed")

      assert {:ok, %{notices: 1, withdrawn: 1, archived: 1, errors: 0}} =
               RawLoader.run(store, test_actor())

      assert is_nil(notice_by_id(id))
      assert archived?(Notice, held.id)
    end

    test "keeps a held case that has an enrichment, with a warning", %{tmp_dir: store} do
      id = HseRawStore.put_case(store)
      assert {:ok, %{created: 1}} = RawLoader.run(store, test_actor())
      held = case_by_id(id)

      {:ok, _} =
        Enforcement.create_enrichment(
          %{case_id: held.id, layperson_summary: "x", model_version: "m"},
          actor: test_actor()
        )

      withdraw(store, "case", id)

      log =
        ExUnit.CaptureLog.capture_log([level: :warning], fn ->
          assert {:ok, %{withdrawn: 1, archived: 0, errors: 0}} =
                   RawLoader.run(store, test_actor())
        end)

      assert log =~ "has an enrichment, so it is kept"
      assert case_by_id(id)
      assert offence_ids(held) != []
    end

    test "a body again for an archived case leaves it archived, with a warning",
         %{tmp_dir: store} do
      id = HseRawStore.put_case(store)
      assert {:ok, %{created: 1}} = RawLoader.run(store, test_actor())
      held = case_by_id(id)
      withdraw(store, "case", id)
      assert {:ok, %{archived: 1}} = RawLoader.run(store, test_actor())

      HseRawStore.put_case(store, HseRawStore.fixture("case_detail.json"), "changed")

      log =
        ExUnit.CaptureLog.capture_log([level: :warning], fn ->
          assert {:ok, %{cases: 1, returned: 1, created: 0, updated: 0, errors: 0}} =
                   RawLoader.run(store, test_actor())
        end)

      assert log =~ "left archived"
      refute log =~ "failed"
      assert is_nil(case_by_id(id))
      assert archived?(Case, held.id)
    end
  end

  # HSE's current body for the case becomes null; its other files stay.
  defp withdraw(store, kind, id), do: HseRawStore.put(store, kind, id, nil, "changed")

  defp archived?(resource, id) do
    resource
    |> Ash.Query.for_read(:read_archived, %{}, actor: test_actor())
    |> Ash.Query.filter(id == ^id and not is_nil(archived_at))
    |> Ash.exists?()
  end

  describe "untrusted input" do
    test "a path outside the store and a gzip bomb fail alone; the batch loads",
         %{tmp_dir: store} do
      File.mkdir_p!(Path.join(store, "cases/1"))

      File.write!(
        Path.join(store, "cases/1/case.json.gz"),
        :zlib.gzip(:binary.copy(" ", 17_000_000))
      )

      File.write!(
        Path.join(store, "index.jsonl"),
        ~s({"kind":"case","id":"x","path":"cases/../../../etc/case.json.gz"}\n) <>
          ~s({"kind":"case","id":"1","path":"cases/1/case.json.gz"}\n)
      )

      HseRawStore.put_notice(store)

      assert {:ok, %{lines: 4, cases: 1, notices: 1, created: 1, errors: 1}} =
               RawLoader.run(store, test_actor())
    end
  end

  describe "no store" do
    test "nil or a folder without an index is skipped", %{tmp_dir: store} do
      assert {:ok, %{skipped: :no_store}} = RawLoader.run(nil, test_actor())
      assert {:ok, %{skipped: :no_store}} = RawLoader.run(store, test_actor())
      assert is_nil(cursor())
    end
  end
end
