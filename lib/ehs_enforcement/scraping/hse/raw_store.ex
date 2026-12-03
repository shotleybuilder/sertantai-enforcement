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
  """

  @type entry :: {:case | :notice, String.t()}

  @case_kinds ~w(case case_breaches case_linked)
  @notice_kinds ~w(notice notice_breaches)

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
    with {:ok, data} <- read_from(index_path(store), offset) do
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
  @spec read_json(Path.t(), Path.t()) :: {:ok, term()} | {:error, term()}
  def read_json(store, path) do
    case File.read(Path.join(store, path)) do
      {:ok, gz} -> decode(gz, path)
      {:error, :enoent} -> {:ok, nil}
      {:error, reason} -> {:error, {:read, path, reason}}
    end
  end

  defp decode(gz, path) do
    gz |> :zlib.gunzip() |> Jason.decode()
  rescue
    error -> {:error, {:gunzip, path, error}}
  end

  defp record(%{"kind" => kind, "path" => path}) when kind in @case_kinds,
    do: [{:case, Path.dirname(path)}]

  defp record(%{"kind" => kind, "path" => path}) when kind in @notice_kinds,
    do: [{:notice, Path.dirname(path)}]

  defp record(_line), do: []

  defp read_from(path, offset) do
    case File.open(path, [:read, :binary]) do
      {:ok, io} ->
        try do
          {:ok, _} = :file.position(io, offset)

          case IO.binread(io, :eof) do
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
      [line, rest] ->
        case Jason.decode(line) do
          {:ok, decoded} ->
            take_lines(rest, offset + byte_size(line) + 1, left - 1, [decoded | acc])

          {:error, _} ->
            {:error, {:bad_line, offset}}
        end

      [_partial] ->
        {:ok, Enum.reverse(acc), offset}
    end
  end
end
