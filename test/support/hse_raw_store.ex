defmodule EhsEnforcement.HseRawStore do
  @moduledoc """
  Builds an HSE raw store in a test's `tmp_dir`, laid out as `tools/hse-pull`
  writes it: gzipped bodies under `cases/<id>/` and `notices/<id>/`, and one
  `index.jsonl` line per file written. The bodies default to the anonymised
  fixtures in `test/fixtures/hse/api/`.
  """

  @fixtures Path.expand("../fixtures/hse/api", __DIR__)

  @files %{
    "case" => {"cases", "case.json.gz"},
    "case_breaches" => {"cases", "breaches.json.gz"},
    "case_linked" => {"cases", "linked.json.gz"},
    "notice" => {"notices", "notice.json.gz"},
    "notice_breaches" => {"notices", "breaches.json.gz"}
  }

  @doc "A fixture body, decoded."
  def fixture(name), do: @fixtures |> Path.join(name) |> File.read!() |> Jason.decode!()

  @doc ~S(Writes one file and appends its index line; `change` is "new" or "changed".)
  def put(store, kind, id, body, change \\ "new") do
    {dir, file} = Map.fetch!(@files, kind)
    path = Path.join([dir, id, file])
    raw = Jason.encode!(body)
    File.mkdir_p!(Path.join(store, Path.dirname(path)))
    File.write!(Path.join(store, path), :zlib.gzip(raw))
    index_line(store, %{kind: kind, register: nil, id: id, path: path, change: change}, raw)
  end

  @doc "Appends a search page line (the loader skips these)."
  def put_search(store, register, page) do
    path = "search/#{register}/2026-12-02/page-#{page}.json.gz"

    index_line(
      store,
      %{kind: "search", register: register, id: nil, path: path, change: "new"},
      ""
    )
  end

  @doc "The fixture case (4900001) with its breaches and linked cases."
  def put_case(store, detail \\ fixture("case_detail.json"), change \\ "new") do
    id = detail["caseNo"]
    _ = put(store, "case", id, detail, change)
    _ = put(store, "case_breaches", id, fixture("case_breaches.json"), change)
    _ = put(store, "case_linked", id, fixture("case_linked.json"), change)
    id
  end

  @doc "The fixture notice (316288634) with its breaches."
  def put_notice(store, detail \\ fixture("notice_detail.json"), change \\ "new") do
    id = detail["noticeNo"]
    _ = put(store, "notice", id, detail, change)
    _ = put(store, "notice_breaches", id, fixture("notice_breaches.json"), change)
    id
  end

  defp index_line(store, line, raw) do
    line =
      Map.merge(line, %{
        ts: DateTime.to_iso8601(DateTime.utc_now()),
        sha256: Base.encode16(:crypto.hash(:sha256, raw), case: :lower),
        bytes: byte_size(raw)
      })

    File.write!(Path.join(store, "index.jsonl"), Jason.encode!(line) <> "\n", [:append])
    line
  end
end
