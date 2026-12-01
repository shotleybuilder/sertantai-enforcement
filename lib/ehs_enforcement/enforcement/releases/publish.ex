defmodule EhsEnforcement.Enforcement.Releases.Publish do
  @moduledoc """
  Publishes an approved release into `public` (`admin-production-split.md`
  §4.4, step 4). In one transaction:
  1. re-verifies the items' hashes, then reads the published copy of every item's row (its before-image, nil
     for a row that isn't published yet) and stores it on the item;
  2. in `public`: upserts the frozen upserts, parents first, then really
     deletes the tombstones, children first, then rebuilds the metrics;
  3. back in `workbench`: marks the cleared holds whose rows it carried as
     released, and the release `published`.

  Any error rolls all of it back; the release is then marked `failed`.
  """

  require Logger

  alias EhsEnforcement.Enforcement.Releases

  alias EhsEnforcement.Enforcement.Releases.{
    Apply,
    Draft,
    Frozen,
    Published,
    Release,
    ReleaseHold,
    ReleaseItem
  }

  alias EhsEnforcement.Repo

  @timeout :timer.minutes(10)

  @spec run(Ash.Resource.Record.t(), term()) :: {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def run(%Release{} = release, actor) do
    with {:ok, release} <- update(release, :start_publishing, %{}, actor),
         {:ok, items} <- Releases.items(release, actor) do
      try do
        Repo.transaction(fn -> publish!(release, items, actor) end, timeout: @timeout)
      rescue
        error -> {:error, Exception.message(error)}
      end
      |> case do
        {:ok, published} ->
          {:ok, published}

        {:error, reason} ->
          Logger.error("Release #{release.id} failed to publish: #{inspect(reason)}")
          {:ok, _failed} = update(release, :mark_failed, %{error: error_text(reason)}, actor)
          {:error, reason}
      end
    end
  end

  defp publish!(release, items, actor) do
    # Approval re-hashed the batch; so does Publish, in case an item changed
    # between the approval and this job.
    with {:error, reason} <- Releases.verify_hash(release, actor), do: Repo.rollback(reason)

    items |> before_images(actor) |> store_before_images!(items, actor)

    {upserts, deletes} = Enum.split_with(items, &(&1.op == :upsert))

    Published.with_published(fn ->
      upserts |> Enum.group_by(& &1.source_table, & &1.row) |> Apply.upsert!(actor)
      deletes |> Enum.group_by(& &1.source_table, & &1.row_id) |> Apply.purge!(actor)
      Apply.refresh_metrics!()
    end)

    mark_holds_released!(release, items, actor)

    case update(release, :mark_published, %{}, actor) do
      {:ok, published} -> published
      {:error, error} -> Repo.rollback(error)
    end
  end

  # %{{table, row_id} => frozen published row}
  defp before_images(items, actor) do
    items
    |> Enum.group_by(& &1.source_table, & &1.row_id)
    |> Enum.flat_map(fn {table, ids} ->
      table
      |> Draft.resource!()
      |> Published.rows_by_id(ids, actor)
      |> Enum.map(fn {id, record} -> {{table, id}, Frozen.freeze(record)} end)
    end)
    |> Map.new()
  end

  # One upsert per batch, not an update per item (6b F1).
  defp store_before_images!(before_images, items, actor) do
    inputs =
      for item <- items, image = Map.get(before_images, {item.source_table, item.row_id}) do
        item
        |> Map.take([:release_id, :source_table, :row_id, :op, :row, :sha256])
        |> Map.put(:before_image, image)
      end

    %Ash.BulkResult{status: :success} =
      Ash.bulk_create(inputs, ReleaseItem, :store_before_image,
        actor: actor,
        batch_size: 500,
        return_errors?: true,
        stop_on_error?: true,
        return_notifications?: true
      )

    :ok
  end

  defp mark_holds_released!(release, items, actor) do
    carried = MapSet.new(items, &{&1.source_table, &1.row_id})

    ReleaseHold
    |> Ash.Query.for_read(:cleared_unreleased, %{}, actor: actor)
    |> Ash.read!()
    |> Enum.filter(&MapSet.member?(carried, {&1.source_table, &1.row_id}))
    |> Enum.each(fn hold ->
      hold
      |> Ash.Changeset.for_update(:mark_released, %{released_in_id: release.id}, actor: actor)
      |> Ash.update!(return_notifications?: true)
    end)
  end

  defp error_text(reason) when is_binary(reason), do: reason
  defp error_text(reason), do: inspect(reason, limit: 50)

  defp update(release, action, params, actor) do
    release
    |> Ash.Changeset.for_update(action, params, actor: actor)
    |> Ash.update(return_notifications?: true)
    |> case do
      {:ok, release, _notifications} -> {:ok, release}
      other -> other
    end
  end
end
