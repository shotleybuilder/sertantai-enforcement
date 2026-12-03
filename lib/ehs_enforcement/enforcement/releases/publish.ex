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

  The items are read a chunk at a time (`Releases.stream_items/3`, #38): one
  pass stores the before-images, a second applies the upserts, parents
  first, and keeps only the ids to delete and the keys it carried.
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
    with {:ok, release} <- update(release, :start_publishing, %{}, actor) do
      try do
        Repo.transaction(fn -> publish!(release, actor) end, timeout: @timeout)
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

  defp publish!(release, actor) do
    # Approval re-hashed the batch; so does Publish, in case an item changed
    # between the approval and this job.
    with {:error, reason} <- Releases.verify_hash(release, actor), do: Repo.rollback(reason)

    # Every before-image is read before anything in public changes.
    each_chunk(release, actor, &store_before_images!(&1, &2, actor))

    {deletes, carried} =
      Enum.reduce(Draft.resources(), {%{}, MapSet.new()}, fn {table, _}, acc ->
        release
        |> Releases.stream_items(table, actor)
        |> Enum.reduce(acc, &apply_upserts!(table, &1, &2, actor))
      end)

    Published.with_published(fn ->
      Apply.purge!(deletes, actor)
      Apply.refresh_metrics!()
    end)

    mark_holds_released!(release, carried, actor)

    case update(release, :mark_published, %{}, actor) do
      {:ok, published} -> published
      {:error, error} -> Repo.rollback(error)
    end
  end

  # Upserts one chunk's rows into public; keeps its delete ids and its keys.
  defp apply_upserts!(table, chunk, {deletes, carried}, actor) do
    {upserts, gone} = Enum.split_with(chunk, &(&1.op == :upsert))
    rows = Enum.map(upserts, & &1.row)

    if rows != [],
      do: Published.with_published(fn -> Apply.upsert!(%{table => rows}, actor) end)

    gone_ids = Enum.map(gone, & &1.row_id)

    {Map.update(deletes, table, gone_ids, &(gone_ids ++ &1)),
     Enum.reduce(chunk, carried, &MapSet.put(&2, {table, &1.row_id}))}
  end

  defp each_chunk(release, actor, fun) do
    for {table, _} <- Draft.resources(), chunk <- Releases.stream_items(release, table, actor) do
      fun.(table, chunk)
    end

    :ok
  end

  # One upsert per chunk, not an update per item (6b F1). A row not yet
  # published has no before-image.
  defp store_before_images!(table, items, actor) do
    published =
      table
      |> Draft.resource!()
      |> Published.rows_by_id(Enum.map(items, & &1.row_id), actor)

    inputs =
      for item <- items, record = published[item.row_id], not is_nil(record) do
        item
        |> Map.take([:release_id, :source_table, :row_id, :op, :row, :sha256])
        |> Map.put(:before_image, Frozen.freeze(record))
      end

    if inputs != [] do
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

    :ok
  end

  defp mark_holds_released!(release, carried, actor) do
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
