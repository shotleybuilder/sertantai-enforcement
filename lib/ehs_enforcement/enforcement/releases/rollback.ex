defmodule EhsEnforcement.Enforcement.Releases.Rollback do
  @moduledoc """
  Rolls back the newest published release (`admin-production-split.md` §4.4,
  step 5). Older releases are refused: they're fixed forward, or with
  point-in-time recovery. In one transaction:
  1. in `public`: restores each item's before-image, parents first (a
     changed row reverts, a deleted row comes back), then really deletes
     each row the release created, children first, then rebuilds the metrics;
  2. back in `workbench`: writes an `active` hold for every row in the
     release, and marks it `rolled_back`.

  Only a person (an admin actor) rolls back. The holds keep the rows out of
  every draft until a person clears them; a scrape writing the row doesn't.

  The items are read a chunk at a time (`Releases.stream_items/3`, #38),
  keeping only the ids of the rows to delete.
  """

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Apply, Draft, Published, Release, ReleaseHold}
  alias EhsEnforcement.Repo

  @timeout :timer.minutes(10)

  @spec run(Ash.Resource.Record.t(), term()) :: {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def run(%Release{} = release, %Actor{role: :admin} = actor) do
    with :ok <- newest_published(release, actor) do
      Repo.transaction(fn -> rollback!(release, actor) end, timeout: @timeout)
    end
  end

  def run(%Release{}, _actor), do: {:error, :rollback_needs_a_person}

  defp newest_published(%Release{status: :published, id: id}, actor) do
    case Release |> Ash.Query.for_read(:latest_published, %{}, actor: actor) |> Ash.read() do
      {:ok, [%Release{id: ^id}]} -> :ok
      {:ok, _other} -> {:error, :not_newest_release}
      error -> error
    end
  end

  defp newest_published(%Release{status: status}, _actor), do: {:error, {:not_published, status}}

  defp rollback!(release, actor) do
    # Parents first: restore each chunk's before-images, hold its rows, and
    # keep the ids of the rows the release created.
    created =
      Map.new(Draft.resources(), fn {table, _} ->
        ids =
          release
          |> Releases.stream_items(table, actor)
          |> Enum.flat_map(&restore_chunk!(release, table, &1, actor))

        {table, ids}
      end)

    Published.with_published(fn ->
      Apply.purge!(created, actor)
      Apply.refresh_metrics!()
    end)

    release
    |> Ash.Changeset.for_update(:mark_rolled_back, %{}, actor: actor)
    |> Ash.update(return_notifications?: true)
    |> case do
      {:ok, rolled_back, _notifications} -> rolled_back
      {:error, error} -> Repo.rollback(error)
    end
  end

  # Restores one chunk's before-images and holds its rows; returns the ids of
  # the rows the release created.
  defp restore_chunk!(release, table, chunk, actor) do
    {restore, new} = Enum.split_with(chunk, &(&1.before_image != nil))
    images = Enum.map(restore, & &1.before_image)

    if images != [],
      do: Published.with_published(fn -> Apply.upsert!(%{table => images}, actor) end)

    hold_all!(release, chunk, actor)
    for item <- new, item.op == :upsert, do: item.row_id
  end

  defp hold_all!(release, items, actor) do
    result =
      items
      |> Enum.map(&%{source_table: &1.source_table, row_id: &1.row_id, release_id: release.id})
      |> Ash.bulk_create(ReleaseHold, :create,
        actor: actor,
        batch_size: 1_000,
        notify?: false,
        return_errors?: true,
        stop_on_error?: true
      )

    if result.status != :success, do: Repo.rollback(result.errors)
  end
end
