defmodule EhsEnforcement.Scraping.Hse.RawStore do
  @moduledoc """
  Reads the HSE raw store that `tools/hse-pull` writes on Jason's PC and pushes
  to the VPS (`HSE_RAW_STORE`; the contract is `tools/hse-pull/README.md`).

  - `index.jsonl` is append-only, one JSON line per file written (new or
    changed). A reader keeps its byte offset and reads only what follows.
  - Each record has a folder: `cases/<id>/` (`case`, `breaches`, `linked`) and
    `notices/<id>/` (`notice`, `breaches`), each `*.json.gz`, HSE's body
    unchanged.

  Pure file reads; no HTTP and no database. `Scraping.Hse.RawLoader` loads the
  records.

  **The files are untrusted input** (stack#13): the store comes from our own
  PC, but the parser is the only check on what's inside. So an index line's
  `path` must be `cases/<id>/<file>` or `notices/<id>/<file>` with a known
  file name, or it's skipped; an index line is at most 64 KB, and
  each read of the index at most 4 MB; a file inflates to at most 16 MB.
  """

  require Logger

  @type entry :: {:case | :notice, String.t()}

  @case_kinds ~w(case case_breaches case_linked)
  @notice_kinds ~w(notice notice_breaches)

  @folders %{
    "cases" => {:case, ~w(case.json.gz breaches.json.gz linked.json.gz)},
    "notices" => {:notice, ~w(notice.json.gz breaches.json.gz)}
  }

  @max_line 64 * 1024
  @max_read 4 * 1024 * 1024
  @max_inflated 16 * 1024 * 1024

  @doc "The index's path in a store."
  @spec index_path(Path.t()) :: Path.t()
  def index_path(store), do: Path.join(store, "index.jsonl")

  @doc """
  Up to `max_lines` complete index lines from byte `offset`, decoded, and the
  offset just past the last one read. A line still being written (no `\\n`
  yet) is left for the next read.
  """
  @spec read_new(Path.t(), non_neg_integer(), pos_integer()) ::
          {:ok, [map()], non_neg_integer()} | {:error, term()}
  def read_new(store, offset, max_lines) do
    with {:ok, data} <-
           read_from(index_path(store), offset, min(max_lines * @max_line, @max_read)) do
      take_lines(data, offset, max_lines, [])
    end
  end

  @doc """
  The records the lines name, each once, in first-seen order: `{:case, dir}`
  or `{:notice, dir}`, where `dir` is the record's folder relative to the
  store. Search pages are skipped.
  """
  @spec records([map()]) :: [entry()]
  def records(lines) do
    lines
    |> Enum.flat_map(&record/1)
    |> Enum.uniq()
  end

  @doc """
  A store file gunzipped and decoded. A missing file is `{:ok, nil}` (a case's
  `linked` or a notice's `breaches` can be absent).
  """
  def read_json(store, path) do
    case File.read(Path.join(store, path)) do
      {:ok, gz} -> decode(gz, path)
      {:error, :enoent} -> {:ok, nil}
      {:error, reason} -> {:error, {:read, path, reason}}
    end
  end

  defp decode(gz, path) do
    case inflate(gz) do
      {:ok, json} -> Jason.decode(json)
      :too_large -> {:error, {:too_large, path}}
    end
  rescue
    error -> {:error, {:gunzip, path, error}}
  end

  # gunzip, a piece at a time, refusing more than @max_inflated (a gzip bomb).
  defp inflate(gz) do
    z = :zlib.open()

    try do
      :ok = :zlib.inflateInit(z, 31)
      inflate(z, :zlib.safeInflate(z, gz), [], 0)
    after
      :zlib.close(z)
    end
  end

  defp inflate(z, {status, out}, acc, size) do
    size = size + IO.iodata_length(out)

    cond do
      size > @max_inflated -> :too_large
      status == :finished -> {:ok, IO.iodata_to_binary(Enum.reverse([out | acc]))}
      true -> inflate(z, :zlib.safeInflate(z, []), [out | acc], size)
    end
  end

  defp record(%{"kind" => kind, "path" => path} = line)
       when kind in @case_kinds or kind in @notice_kinds do
    expected = if kind in @case_kinds, do: :case, else: :notice

    case folder(path) do
      {^expected, dir} ->
        [{expected, dir}]

      _ ->
        Logger.warning(
          "HSE raw store: skipped an index line with a bad path: #{inspect(line, limit: 10, printable_limit: 200)}"
        )

        []
    end
  end

  defp record(_line), do: []

  # `cases/<id>/<file>` or `notices/<id>/<file>`, nothing else.
  defp folder(path) when is_binary(path) do
    with {:ok, safe} <- Path.safe_relative(path),
         true <- safe == path,
         [top, id, file] <- String.split(path, "/"),
         {kind, files} <- Map.get(@folders, top),
         true <- id_segment?(id) and file in files do
      {kind, top <> "/" <> id}
    else
      _ -> :error
    end
  end

  defp folder(_path), do: :error

  defp id_segment?(id),
    do: id not in ["", ".", ".."] and not String.contains?(id, ["\\", <<0>>])

  defp read_from(path, offset, limit) do
    case File.open(path, [:read, :binary]) do
      {:ok, io} ->
        try do
          {:ok, _} = :file.position(io, offset)

          case IO.binread(io, limit) do
            :eof -> {:ok, ""}
            data when is_binary(data) -> {:ok, data}
            {:error, reason} -> {:error, {:read, path, reason}}
          end
        after
          File.close(io)
        end

      {:error, reason} ->
        {:error, {:open, path, reason}}
    end
  end

  defp take_lines(_data, offset, 0, acc), do: {:ok, Enum.reverse(acc), offset}

  defp take_lines(data, offset, left, acc) do
    case :binary.split(data, "\n") do
      [line, _rest] when byte_size(line) > @max_line ->
        {:error, {:line_too_long, offset}}

      [line, rest] ->
        case Jason.decode(line) do
          {:ok, decoded} ->
            take_lines(rest, offset + byte_size(line) + 1, left - 1, [decoded | acc])

          {:error, _} ->
            {:error, {:bad_line, offset}}
        end

      [partial] when acc == [] and byte_size(partial) > @max_line ->
        {:error, {:line_too_long, offset}}

      [_partial] ->
        {:ok, Enum.reverse(acc), offset}
    end
  end
end
