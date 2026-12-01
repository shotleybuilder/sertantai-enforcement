defmodule EhsEnforcement.Enforcement.Releases.Draft do
  @moduledoc """
  Drafts a release: freezes the batch (`admin-production-split.md` §4.4, step 1).

  For each shared table, the draft takes from `workbench`, archived rows
  included:
  - every row whose `updated_at` is later than the newest published release's
    watermark (every row, when nothing is published yet);
  - plus every row whose hold is cleared but not yet released, whatever its
    `updated_at`;
  - minus every row whose hold is still active.

  An archived row becomes a `delete` item, any other an `upsert`. Each item
  holds a frozen JSON copy of the row and its sha256. The release's watermark
  is the newest `updated_at` among its items (never lower than the last
  published one). Rows changed after the draft go into the next release.

  Only one release may be open (draft to publishing) at a time.
  """

  require Ash.Query

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Frozen, Release, ReleaseHold, ReleaseItem}
  alias EhsEnforcement.Repo

  # Parents before children, the order Publish (6b) applies them in.
  @resources [
    {"agencies", Enforcement.Agency},
    {"offenders", Enforcement.Offender},
    {"legislation", Enforcement.Legislation},
    {"cases", Enforcement.Case},
    {"notices", Enforcement.Notice},
    {"offences", Enforcement.Offence}
  ]

  @batch_size 1_000

  # A full draft (every row, about 90k in dev) writes for longer than Ecto's 15 s default.
  @timeout :timer.minutes(2)

  @doc "The release tables and their resources, parents first."
  def resources, do: @resources

  @doc "The resource for a release table name."
  def resource!(table), do: @resources |> List.keyfind!(table, 0) |> elem(1)

  @spec run(term()) :: {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def run(actor) do
    with :ok <- refuse_if_open(actor),
         {:ok, last_watermark} <- last_watermark(actor),
         {:ok, holds} <- holds(actor) do
      rows = collect(last_watermark, holds, actor)

      if rows == [] do
        {:error, :nothing_to_release}
      else
        rows |> write(last_watermark, actor) |> explain_conflict(actor)
      end
    end
  end

  # Another draft opened between the check and the insert: the releases_one_open
  # index refused this one. Report it as the check would have.
  defp explain_conflict({:error, _error} = result, actor) do
    case refuse_if_open(actor) do
      {:error, {:release_open, _, _}} = open -> open
      _ -> result
    end
  end

  defp explain_conflict(result, _actor), do: result

  defp refuse_if_open(actor) do
    case Release |> Ash.Query.for_read(:open, %{}, actor: actor) |> Ash.read() do
      {:ok, []} -> :ok
      {:ok, [open | _]} -> {:error, {:release_open, open.id, open.status}}
      error -> error
    end
  end

  defp last_watermark(actor) do
    case Release |> Ash.Query.for_read(:latest_published, %{}, actor: actor) |> Ash.read() do
      {:ok, [%Release{watermark: watermark}]} -> {:ok, watermark}
      {:ok, []} -> {:ok, nil}
      error -> error
    end
  end

  # %{table => %{active: [row_id], cleared: [row_id]}}
  defp holds(actor) do
    with {:ok, active} <- read_holds(:active, actor),
         {:ok, cleared} <- read_holds(:cleared_unreleased, actor) do
      by_table = fn holds -> Enum.group_by(holds, & &1.source_table, & &1.row_id) end
      active = by_table.(active)
      cleared = by_table.(cleared)

      {:ok,
       Map.new(@resources, fn {table, _} ->
         {table, %{active: Map.get(active, table, []), cleared: Map.get(cleared, table, [])}}
       end)}
    end
  end

  defp read_holds(action, actor) do
    ReleaseHold |> Ash.Query.for_read(action, %{}, actor: actor) |> Ash.read()
  end

  defp collect(watermark, holds, actor) do
    Enum.flat_map(@resources, fn {table, resource} ->
      %{active: active, cleared: cleared} = Map.fetch!(holds, table)

      resource
      |> Ash.Query.for_read(:read_archived, %{}, actor: actor)
      |> changed_since(watermark, cleared)
      |> not_held(active)
      |> Ash.read!()
      |> Enum.map(&{table, &1})
    end)
  end

  defp changed_since(query, nil, _cleared), do: query

  defp changed_since(query, watermark, cleared),
    do: Ash.Query.filter(query, updated_at > ^watermark or id in ^cleared)

  defp not_held(query, []), do: query
  defp not_held(query, active), do: Ash.Query.filter(query, id not in ^active)

  defp write(rows, last_watermark, actor) do
    items = Enum.map(rows, &item/1)
    watermark = rows |> Enum.map(fn {_, row} -> row.updated_at end) |> newest(last_watermark)

    counts =
      items
      |> Enum.group_by(& &1.source_table)
      |> Map.new(fn {table, items} ->
        {table, items |> Enum.frequencies_by(&to_string(&1.op))}
      end)

    Repo.transaction(
      fn ->
        with {:ok, release} <- open_draft(actor),
             :ok <- insert_items(release, items, actor),
             {:ok, release} <- freeze(release, watermark, items, counts, actor) do
          release
        else
          {:error, error} -> Repo.rollback(error)
        end
      end,
      timeout: @timeout
    )
  end

  defp item({table, record}) do
    row = Frozen.freeze(record)

    %{
      source_table: table,
      row_id: record.id,
      op: if(record.archived_at, do: :delete, else: :upsert),
      row: row,
      sha256: Frozen.hash(row)
    }
  end

  defp newest(timestamps, nil), do: Enum.max(timestamps, DateTime)
  defp newest(timestamps, last), do: Enum.max([last | timestamps], DateTime)

  defp open_draft(actor) do
    Release
    |> Ash.Changeset.for_create(
      :open_draft,
      %{drafted_by_login: Releases.actor_login(actor), sample_seed: :rand.uniform(2_147_483_647)},
      actor: actor
    )
    |> Ash.create(return_notifications?: true)
    |> without_notifications()
  end

  defp insert_items(release, items, actor) do
    result =
      items
      |> Enum.map(&Map.put(&1, :release_id, release.id))
      |> Ash.bulk_create(ReleaseItem, :create,
        actor: actor,
        batch_size: @batch_size,
        notify?: false,
        return_errors?: true,
        stop_on_error?: true
      )

    case result do
      %Ash.BulkResult{status: :success} -> :ok
      %Ash.BulkResult{errors: errors} -> {:error, errors}
    end
  end

  defp freeze(release, watermark, items, counts, actor) do
    release
    |> Ash.Changeset.for_update(
      :freeze,
      %{watermark: watermark, items_hash: Frozen.items_hash(items), counts: counts},
      actor: actor
    )
    |> Ash.update(return_notifications?: true)
    |> without_notifications()
  end

  # Inside the draft's transaction: these resources have no notifiers, so the
  # notifications are dropped rather than reported as missed.
  defp without_notifications({:ok, record, _notifications}), do: {:ok, record}
  defp without_notifications(error), do: error
end
