defmodule EhsEnforcement.Scraping.Hse.RawStoreTest do
  use ExUnit.Case, async: true

  alias EhsEnforcement.HseRawStore
  alias EhsEnforcement.Scraping.Hse.{CaseScraper, NoticeScraper, RawStore}

  @moduletag :tmp_dir

  describe "read_new/3" do
    test "reads every complete line and the offset past them", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      size = File.stat!(RawStore.index_path(store)).size

      assert {:ok, lines, ^size} = RawStore.read_new(store, 0, 100)
      assert Enum.map(lines, & &1["kind"]) == ~w(case case_breaches case_linked)
    end

    test "reads on from an offset, and nothing when there's nothing new", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      {:ok, _, offset} = RawStore.read_new(store, 0, 100)
      HseRawStore.put_notice(store)

      assert {:ok, lines, offset2} = RawStore.read_new(store, offset, 100)
      assert Enum.map(lines, & &1["kind"]) == ~w(notice notice_breaches)
      assert {:ok, [], ^offset2} = RawStore.read_new(store, offset2, 100)
    end

    test "stops at max_lines with the offset after the last line read", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      {:ok, [first], offset} = RawStore.read_new(store, 0, 1)
      assert first["kind"] == "case"

      assert {:ok, [second, third], _} = RawStore.read_new(store, offset, 100)
      assert {second["kind"], third["kind"]} == {"case_breaches", "case_linked"}
    end

    test "leaves a line still being written", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      size = File.stat!(RawStore.index_path(store)).size
      File.write!(RawStore.index_path(store), ~s({"kind":"notice","pa), [:append])

      assert {:ok, lines, ^size} = RawStore.read_new(store, 0, 100)
      assert length(lines) == 3
    end

    test "a line that isn't JSON is an error at its offset", %{tmp_dir: store} do
      HseRawStore.put_case(store)
      size = File.stat!(RawStore.index_path(store)).size
      File.write!(RawStore.index_path(store), "not json\n", [:append])

      assert {:error, {:bad_line, ^size}} = RawStore.read_new(store, 0, 100)
    end

    test "no index is an error", %{tmp_dir: store} do
      assert {:error, {:open, _, :enoent}} = RawStore.read_new(store, 0, 100)
    end
  end

  describe "records/1" do
    test "one record per folder, in order, without search pages", %{tmp_dir: store} do
      HseRawStore.put_search(store, "cases-current", 1)
      HseRawStore.put_case(store)
      HseRawStore.put_notice(store)
      HseRawStore.put_search(store, "notices", 1)
      {:ok, lines, _} = RawStore.read_new(store, 0, 100)

      assert RawStore.records(lines) == [
               {:case, "cases/4900001"},
               {:notice, "notices/316288634"}
             ]
    end
  end

  describe "read_json/2" do
    test "gunzips and decodes; a missing file is nil", %{tmp_dir: store} do
      HseRawStore.put_case(store)

      assert {:ok, %{"caseNo" => "4900001"}} =
               RawStore.read_json(store, "cases/4900001/case.json.gz")

      assert {:ok, nil} = RawStore.read_json(store, "cases/4900001/nope.json.gz")
    end

    test "a file that isn't gzip is an error", %{tmp_dir: store} do
      File.mkdir_p!(Path.join(store, "cases/1"))
      File.write!(Path.join(store, "cases/1/case.json.gz"), "plain")

      assert {:error, {:gunzip, "cases/1/case.json.gz", _}} =
               RawStore.read_json(store, "cases/1/case.json.gz")
    end
  end

  describe "the HTTP-free builders" do
    test "a case's basic fields from its detail" do
      case_data = CaseScraper.basic_from_detail(HseRawStore.fixture("case_detail.json"))

      assert case_data.regulator_id == "4900001"
      assert case_data.offender_name == "Example Builders Ltd"
      assert case_data.offence_action_date == "2025-01-14"
      assert case_data.offender_local_authority == "Bradford"
    end

    test "a case's related cases from its linked list" do
      linked = HseRawStore.fixture("case_linked.json")

      assert CaseScraper.related_from(linked, "4900001") == "HSE_4900002"
      assert CaseScraper.related_from([], "4900001") == nil
      assert CaseScraper.related_from(nil, "4900001") == nil
    end

    test "a notice's basic fields from its detail" do
      notice = NoticeScraper.basic_from_detail(HseRawStore.fixture("notice_detail.json"))

      assert notice == %{
               regulator_id: "316288634",
               offender_name: "Example Recipient 1 Ltd",
               offence_action_type: "Improvement Notice",
               offence_action_date: "2026-10-23",
               offender_local_authority: "Exeter",
               offender_sic: "22220 - MF OF PLASTIC PACKING GOODS",
               offender_country: "England"
             }
    end

    test "a notice's breaches, in breach order" do
      breaches = HseRawStore.fixture("notice_breaches.json")

      assert %{offence_breaches: [first | _] = texts} =
               NoticeScraper.breaches_from(Enum.reverse(breaches))

      assert length(texts) == 3
      assert first =~ "Section 2"
      assert NoticeScraper.breaches_from(nil) == %{offence_breaches: []}
    end
  end
end
