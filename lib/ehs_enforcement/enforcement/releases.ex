defmodule EhsEnforcement.Enforcement.Releases do
  @moduledoc """
  Releases: how data moves from `workbench` to `public`, the published copy
  (`admin-production-split.md` §4.4).

  - `draft/1` freezes a batch of changed rows into a release;
  - `run_checks/2` runs the check set and approves automatically when every
    check passes, holds the release for a person on a warning, and stops it
    on a block;
  - `approve/2` and `reject/2` are a person's decision on a held release;
  - an approval, automatic or by a person, enqueues `Workers.PublishRelease`,
    which runs `publish/2`;
  - `request_rollback/2` (a person) enqueues `Workers.RollbackRelease`, which
    runs `rollback/2` on the newest published release.

  6a built the draft, checks and approval; 6b Publish and rollback.
  """

  require Ash.Query
  import Ash.Expr

  alias EhsEnforcement.Admin.Actor

  alias EhsEnforcement.Enforcement.Releases.{
    Checks,
    Chunks,
    Draft,
    Frozen,
    Publish,
    Published,
    Release,
    ReleaseItem,
    Rollback,
    Workers
  }

  @doc "Drafts a release from `workbench`. See `EhsEnforcement.Enforcement.Releases.Draft`."
  @spec draft(Actor.t()) :: {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def draft(actor), do: Draft.run(actor)

  @doc """
  Runs the check set on a drafted release and records the outcome:
  `checks_failed` on any block, `awaiting_approval` on any warning, else
  `approved` by `"auto"` once the items' hashes verify.
  """
  @spec run_checks(Ash.Resource.Record.t(), Actor.t()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def run_checks(%Release{} = release, actor) do
    with {:ok, release} <- update(release, :start_checks, %{}, actor) do
      results = Checks.run_release(release, actor)

      release
      |> update(:record_checks, outcome(release, results, actor), actor)
      |> enqueue_publish_if_approved()
    end
  end

  defp outcome(release, results, actor) do
    levels = results |> Map.values() |> Enum.map(& &1["result"])

    base = %{check_results: results, check_set_version: Checks.version()}

    cond do
      "block" in levels ->
        Map.put(base, :status, :checks_failed)

      "warn" in levels ->
        Map.put(base, :status, :awaiting_approval)

      true ->
        case verify_hash(release, actor) do
          :ok ->
            Map.merge(base, %{
              status: :approved,
              approved_by_login: "auto",
              approved_at: DateTime.utc_now()
            })

          {:error, reason} ->
            hash = %{"result" => "block", "detail" => %{"error" => reason}}

            Map.merge(base, %{
              status: :checks_failed,
              check_results: Map.put(results, "hash", hash)
            })
        end
    end
  end

  @doc "A person approves a release held by a warning (an admin actor only)."
  @spec approve(Ash.Resource.Record.t(), Actor.t()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def approve(%Release{} = release, actor),
    do: release |> update(:approve, %{}, actor) |> enqueue_publish_if_approved()

  @doc "A person rejects a release held by a warning (an admin actor only)."
  @spec reject(Ash.Resource.Record.t(), Actor.t()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def reject(%Release{} = release, actor), do: update(release, :reject, %{}, actor)

  @doc "Publishes an approved release into `public`. See `Releases.Publish`."
  @spec publish(Ash.Resource.Record.t(), Actor.t()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def publish(%Release{} = release, actor), do: Publish.run(release, actor)

  @doc "Rolls back the newest published release (an admin actor). See `Releases.Rollback`."
  @spec rollback(Ash.Resource.Record.t(), Actor.t()) ::
          {:ok, Ash.Resource.Record.t()} | {:error, term()}
  def rollback(%Release{} = release, actor), do: Rollback.run(release, actor)

  @doc "A person asks for the newest published release to be rolled back, as a job."
  @spec request_rollback(Ash.Resource.Record.t(), Actor.t()) ::
          {:ok, Oban.Job.t()} | {:error, term()}
  def request_rollback(%Release{} = release, %Actor{role: :admin, login: login}),
    do: %{release_id: release.id, login: login} |> Workers.RollbackRelease.new() |> Oban.insert()

  def request_rollback(_release, _actor), do: {:error, :rollback_needs_a_person}

  defp enqueue_publish_if_approved({:ok, %Release{status: :approved} = release}) do
    case %{release_id: release.id} |> Workers.PublishRelease.new() |> Oban.insert() do
      {:ok, _job} -> {:ok, release}
      error -> error
    end
  end

  defp enqueue_publish_if_approved(result), do: result

  @doc """
  A sample of each table's items for a person to review: up to `per_table`
  items, the same ones every time for a release (ordered by an md5 of the
  row id and the release's `sample_seed`). Each item comes with the
  published row it replaces: its `before_image` once published, else the
  live published copy (nil for a new row).

  Returns `%{table => [%{item: item, before: map | nil}]}`.
  """
  @spec sample(Ash.Resource.Record.t(), Actor.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def sample(%Release{} = release, actor, opts \\ []) do
    per_table = Keyword.get(opts, :per_table, 50)
    seed = to_string(release.sample_seed || 0)

    Enum.reduce_while(Draft.resources(), {:ok, %{}}, fn {table, resource}, {:ok, acc} ->
      ReleaseItem
      |> Ash.Query.for_read(:for_release, %{release_id: release.id}, actor: actor)
      |> Ash.Query.filter(source_table == ^table)
      |> Ash.Query.sort([
        {calc(fragment("md5(?::text || ?)", row_id, ^seed), type: :string), :asc}
      ])
      |> Ash.Query.limit(per_table)
      |> Ash.read()
      |> case do
        {:ok, items} ->
          {:cont, {:ok, Map.put(acc, table, with_before(items, release, resource, actor))}}

        error ->
          {:halt, error}
      end
    end)
  end

  defp with_before(items, %Release{status: status}, _resource, _actor)
       when status in [:published, :rolled_back],
       do: Enum.map(items, &%{item: &1, before: &1.before_image})

  defp with_before(items, _release, resource, actor) do
    published =
      resource
      |> Published.rows_by_id(Enum.map(items, & &1.row_id), actor)
      |> Map.new(fn {id, record} -> {id, Frozen.freeze(record)} end)

    Enum.map(items, &%{item: &1, before: Map.get(published, &1.row_id)})
  end

  @doc "The release's items."
  @spec items(Ash.Resource.Record.t(), Actor.t()) ::
          {:ok, [Ash.Resource.Record.t()]} | {:error, term()}
  def items(%Release{id: id}, actor) do
    ReleaseItem
    |> Ash.Query.for_read(:for_release, %{release_id: id}, actor: actor)
    |> Ash.read()
  end

  @doc """
  A release's items for one table, as a lazy stream of chunks by `row_id`
  (`Releases.Chunks`), so no caller holds every item at once (#38).
  """
  @spec stream_items(Ash.Resource.Record.t(), String.t(), Actor.t()) :: Enumerable.t()
  def stream_items(%Release{id: id}, table, actor) do
    ReleaseItem
    |> Ash.Query.for_read(:for_release, %{release_id: id}, actor: actor)
    |> Ash.Query.filter(source_table == ^table)
    |> Chunks.stream(:row_id)
  end

  @doc """
  Re-hashes every item from its frozen row and recomputes the release's
  `items_hash`: `:ok` only if both match what the draft stored. Reads the
  items a chunk at a time and keeps only their keys and hashes.
  """
  @spec verify_hash(Ash.Resource.Record.t(), Actor.t()) :: :ok | {:error, String.t()}
  def verify_hash(%Release{} = release, actor) do
    {keys, tampered} =
      for {table, _} <- Draft.resources(),
          chunk <- stream_items(release, table, actor),
          item <- chunk,
          reduce: {[], 0} do
        {keys, tampered} ->
          key = Map.take(item, [:source_table, :row_id, :sha256])
          {[key | keys], tampered + if(Frozen.hash(item.row) == item.sha256, do: 0, else: 1)}
      end

    cond do
      tampered > 0 ->
        {:error, "#{tampered} item(s) no longer match their hash"}

      Frozen.items_hash(keys) != release.items_hash ->
        {:error, "the release's items no longer match its items_hash"}

      true ->
        :ok
    end
  rescue
    error -> {:error, "the items couldn't be read: #{Exception.message(error)}"}
  end

  @doc ~s(The login recorded for an actor: an admin's login, or "system:<source>".)
  @spec actor_login(Actor.t() | nil) :: String.t() | nil
  def actor_login(%Actor{role: :admin, login: login}), do: login
  def actor_login(%Actor{role: :system, source: source}), do: "system:#{source}"
  def actor_login(_other), do: nil

  defp update(release, action, params, actor) do
    release
    |> Ash.Changeset.for_update(action, params, actor: actor)
    |> Ash.update()
  end
end
