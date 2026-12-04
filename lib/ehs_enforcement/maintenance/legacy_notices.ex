defmodule EhsEnforcement.Maintenance.LegacyNotices do
  @moduledoc """
  Merges the notices only the legacy prod database has into the working copy
  (session 2026-12-04, legacy notice merge; input to split step 8d).

  The legacy rows come from `pg_restore`'s COPY text (`read_copy/1`). Each is
  classed against the working copy by its identity, `(agency_id,
  regulator_id)`:

  - `:junk`: HSE rows of type "Enforcement Notice" with no URL (EA notices
    filed under HSE; `.claude/reviews/2026-12-02-legacy-vs-dev-diff.md` §5.4);
  - `:in_dev`: the working copy has it, and keeps its own version; a row whose
    date, legal section or event reference differs is also a conflict;
  - `:new`: created, with its offender if the working copy has it, or else one
    found or created from the legacy offender row.

  Creating is idempotent: a second run finds every row `:in_dev`.
  """

  alias EhsEnforcement.Enforcement.{Notice, Offender}

  @hse "e6bfd4d4-22a8-496d-84a2-ebbf330df0cb"

  # Legacy columns copied onto the notice as they are
  @copied ~w(regulator_id regulator_ref_number offence_action_type notice_date
             operative_date compliance_date notice_body offence_action_date url
             regulator_event_reference environmental_impact environmental_receptor
             legal_act legal_section regulator_function offence_breaches)a

  # Compared for a conflict when the working copy has the row
  @compared ~w(notice_date legal_section regulator_event_reference)a

  @offender_fields ~w(name postcode local_authority main_activity business_type industry)a

  @type row :: %{String.t() => String.t() | nil}

  @doc """
  Parses one table's COPY text (as `pg_restore -a -t <table>` prints it) into
  maps keyed by column name; `\\N` is nil.
  """
  @spec read_copy(String.t()) :: [row()]
  def read_copy(text) do
    lines = String.split(text, "\n")

    {columns, rest} =
      case Enum.drop_while(lines, &(not String.starts_with?(&1, "COPY "))) do
        [copy | rest] -> {columns(copy), rest}
        [] -> raise ArgumentError, "no COPY line"
      end

    rest
    |> Enum.take_while(&(&1 != "\\."))
    |> Enum.map(fn line ->
      columns |> Enum.zip(line |> String.split("\t") |> Enum.map(&field/1)) |> Map.new()
    end)
  end

  defp columns(copy) do
    [_, list] = Regex.run(~r/\(([^)]*)\)/, copy)
    String.split(list, ", ")
  end

  defp field("\\N"), do: nil

  defp field(text) do
    Regex.replace(~r/\\(.)/, text, fn _, char ->
      case char do
        "t" -> "\t"
        "n" -> "\n"
        "r" -> "\r"
        other -> other
      end
    end)
  end

  @doc "The working copy's notices, as `{agency_id, regulator_id} => compared fields`."
  @spec dev_keys(term()) :: %{{String.t(), String.t()} => map()}
  def dev_keys(actor) do
    Notice
    |> Ash.Query.for_read(:read, %{}, actor: actor)
    |> Ash.Query.select([:agency_id, :regulator_id | @compared])
    |> Ash.read!()
    |> Map.new(fn notice ->
      {{notice.agency_id, notice.regulator_id},
       Map.new(@compared, &{Atom.to_string(&1), text(Map.get(notice, &1))})}
    end)
  end

  @doc """
  Classes each legacy notice: `%{new: [...], junk: [...], in_dev: [...],
  conflicts: [{legacy, dev_fields}]}`. `hse_id` is HSE's agency id (the same
  in legacy and dev).
  """
  @spec classify([row()], map(), String.t()) :: map()
  def classify(rows, dev_keys, hse_id \\ @hse) do
    empty = %{new: [], junk: [], in_dev: [], conflicts: []}

    rows
    |> Enum.reduce(empty, fn row, acc ->
      case class(row, dev_keys, hse_id) do
        {:in_dev, dev} ->
          acc = Map.update!(acc, :in_dev, &[row | &1])
          if conflict?(row, dev), do: Map.update!(acc, :conflicts, &[{row, dev} | &1]), else: acc

        class ->
          Map.update!(acc, class, &[row | &1])
      end
    end)
    |> Map.new(fn {key, list} -> {key, Enum.reverse(list)} end)
  end

  defp class(
         %{"agency_id" => hse_id, "offence_action_type" => "Enforcement Notice", "url" => url},
         _,
         hse_id
       )
       when url in [nil, ""],
       do: :junk

  defp class(row, dev_keys, _hse_id) do
    case Map.fetch(dev_keys, {row["agency_id"], row["regulator_id"]}) do
      {:ok, dev} -> {:in_dev, dev}
      :error -> :new
    end
  end

  defp conflict?(row, dev),
    do: Enum.any?(@compared, &(row[Atom.to_string(&1)] != dev[Atom.to_string(&1)]))

  @doc """
  Creates the `:new` notices. `legacy_offenders` maps a legacy offender id to
  its row; `dev_offenders` is the set of the working copy's offender ids.
  Returns `{:ok, %{notices: n, offenders_resolved: m}}` or the first error.
  """
  @spec create([row()], %{String.t() => row()}, MapSet.t(), term()) ::
          {:ok, map()} | {:error, term()}
  def create(rows, legacy_offenders, dev_offenders, actor) do
    Enum.reduce_while(rows, {:ok, %{notices: 0, offenders_resolved: 0}, %{}}, fn row,
                                                                                 {:ok, counts,
                                                                                  resolved} ->
      with {:ok, offender_id, resolved, found?} <-
             offender_id(row, legacy_offenders, dev_offenders, resolved, actor),
           {:ok, _notice} <- create_notice(row, offender_id, actor) do
        counts = %{
          counts
          | notices: counts.notices + 1,
            offenders_resolved: counts.offenders_resolved + if(found?, do: 1, else: 0)
        }

        {:cont, {:ok, counts, resolved}}
      else
        {:error, reason} -> {:halt, {:error, {row["regulator_id"], reason}}}
      end
    end)
    |> case do
      {:ok, counts, _resolved} -> {:ok, counts}
      error -> error
    end
  end

  @doc "The legacy offender ids `rows` need that the working copy lacks."
  @spec missing_offenders([row()], MapSet.t()) :: [String.t()]
  def missing_offenders(rows, dev_offenders) do
    rows
    |> Enum.map(& &1["offender_id"])
    |> Enum.uniq()
    |> Enum.reject(&MapSet.member?(dev_offenders, &1))
  end

  defp offender_id(row, legacy_offenders, dev_offenders, resolved, actor) do
    id = row["offender_id"]

    cond do
      MapSet.member?(dev_offenders, id) ->
        {:ok, id, resolved, false}

      Map.has_key?(resolved, id) ->
        {:ok, resolved[id], resolved, false}

      true ->
        resolve_offender(id, legacy_offenders, resolved, actor)
    end
  end

  defp resolve_offender(id, legacy_offenders, resolved, actor) do
    with {:ok, legacy} <- Map.fetch(legacy_offenders, id) |> found(id),
         attrs =
           for(
             f <- @offender_fields,
             legacy[Atom.to_string(f)],
             into: %{},
             do: {f, legacy[Atom.to_string(f)]}
           ),
         {:ok, offender} <- Offender.find_or_create_offender(attrs, actor) do
      {:ok, offender.id, Map.put(resolved, id, offender.id), true}
    end
  end

  defp found({:ok, value}, _id), do: {:ok, value}
  defp found(:error, id), do: {:error, "legacy offender #{id} not in the dump"}

  defp create_notice(row, offender_id, actor) do
    attrs =
      @copied
      |> Map.new(&{&1, row[Atom.to_string(&1)]})
      |> Map.put(:last_synced_at, datetime(row["last_synced_at"]))
      |> Map.merge(%{agency_id: row["agency_id"], offender_id: offender_id})

    Ash.create(Notice, attrs, action: :create, actor: actor)
  end

  defp datetime(nil), do: nil

  defp datetime(text) do
    case NaiveDateTime.from_iso8601(text) do
      {:ok, naive} -> naive |> NaiveDateTime.truncate(:second) |> DateTime.from_naive!("Etc/UTC")
      {:error, _} -> nil
    end
  end

  defp text(nil), do: nil
  defp text(%Date{} = date), do: Date.to_iso8601(date)
  defp text(value), do: to_string(value)
end
