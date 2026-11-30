defmodule EhsEnforcementWeb.Api.Admin.ReleasesController do
  @moduledoc """
  Releases for a person (admin-production-split.md §4.4, step 6c): list, show
  with a sample diff, draft, run the checks, approve, reject, ask for a
  rollback, and the active holds. Admin image only. Every call goes through
  `EhsEnforcement.Enforcement.Releases` as the request's actor.

  Draft and checks run in the request (about 30 s each on the full data); an
  approval enqueues Publish, and a rollback is a job.
  """
  use EhsEnforcementWeb, :controller

  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Release, ReleaseHold}

  @list_limit 50

  @doc "GET /api/admin/releases: the newest releases first."
  def index(conn, _params) do
    Release
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(@list_limit)
    |> Ash.read(actor: actor(conn))
    |> respond(conn, fn releases -> Enum.map(releases, &release_json/1) end)
  end

  @doc "GET /api/admin/releases/:id: the release, and a sample of each table's items."
  def show(conn, %{"id" => id}) do
    with {:ok, release} <- get_release(conn, id),
         {:ok, sample} <- Releases.sample(release, actor(conn)) do
      json(conn, %{
        success: true,
        data: Map.put(release_json(release), :sample, sample_json(sample))
      })
    else
      error -> error_response(conn, error)
    end
  end

  @doc "POST /api/admin/releases: drafts a release of everything changed."
  def create(conn, _params) do
    conn |> actor() |> Releases.draft() |> respond(conn, &release_json/1, :created)
  end

  @doc "POST /api/admin/releases/:id/checks"
  def checks(conn, %{"id" => id}), do: act(conn, id, &Releases.run_checks/2)

  @doc "POST /api/admin/releases/:id/approve"
  def approve(conn, %{"id" => id}), do: act(conn, id, &Releases.approve/2)

  @doc "POST /api/admin/releases/:id/reject"
  def reject(conn, %{"id" => id}), do: act(conn, id, &Releases.reject/2)

  @doc "POST /api/admin/releases/:id/rollback: enqueues the rollback of the newest published release."
  def rollback(conn, %{"id" => id}) do
    with {:ok, release} <- get_release(conn, id),
         {:ok, job} <- Releases.request_rollback(release, actor(conn)) do
      conn |> put_status(:accepted) |> json(%{success: true, data: %{job_id: job.id}})
    else
      error -> error_response(conn, error)
    end
  end

  @doc "GET /api/admin/release-holds: the active holds."
  def holds(conn, _params) do
    ReleaseHold
    |> Ash.Query.for_read(:active, %{}, actor: actor(conn))
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read()
    |> respond(conn, fn holds -> Enum.map(holds, &hold_json/1) end)
  end

  @doc "POST /api/admin/release-holds/:id/clear: the row goes into the next draft."
  def clear_hold(conn, %{"id" => id}) do
    actor = actor(conn)

    with {:ok, hold} <- Ash.get(ReleaseHold, id, actor: actor),
         {:ok, cleared} <-
           hold |> Ash.Changeset.for_update(:clear, %{}, actor: actor) |> Ash.update() do
      json(conn, %{success: true, data: hold_json(cleared)})
    else
      error -> error_response(conn, error)
    end
  end

  # --- helpers ------------------------------------------------------------

  defp actor(conn), do: Ash.PlugHelpers.get_actor(conn)

  defp get_release(conn, id), do: Ash.get(Release, id, actor: actor(conn))

  defp act(conn, id, fun) do
    case get_release(conn, id) do
      {:ok, release} -> release |> fun.(actor(conn)) |> respond(conn, &release_json/1)
      error -> error_response(conn, error)
    end
  end

  defp respond(result, conn, to_json, status \\ :ok)

  defp respond({:ok, value}, conn, to_json, status),
    do: conn |> put_status(status) |> json(%{success: true, data: to_json.(value)})

  defp respond(error, conn, _to_json, _status), do: error_response(conn, error)

  defp error_response(conn, {:error, reason}) do
    {status, message} = error_status(reason)
    conn |> put_status(status) |> json(%{success: false, error: message})
  end

  defp error_status(:nothing_to_release),
    do: {:conflict, "Nothing has changed since the last release"}

  defp error_status({:release_open, id, status}),
    do: {:conflict, "Release #{id} is still open (#{status})"}

  defp error_status(:not_newest_release),
    do: {:conflict, "Only the newest published release can be rolled back"}

  defp error_status({:not_published, status}),
    do: {:conflict, "The release is #{status}, not published"}

  defp error_status(:rollback_needs_a_person), do: {:forbidden, "Only a person can roll back"}

  defp error_status(%Ash.Error.Invalid{errors: errors}) do
    if Enum.any?(errors, &match?(%Ash.Error.Query.NotFound{}, &1)),
      do: {:not_found, "Not found"},
      else: {:unprocessable_entity, Exception.message(%Ash.Error.Invalid{errors: errors})}
  end

  defp error_status(%Ash.Error.Forbidden{}), do: {:forbidden, "forbidden"}
  defp error_status(%Ash.Error.Query.NotFound{}), do: {:not_found, "Not found"}
  defp error_status(reason) when is_binary(reason), do: {:unprocessable_entity, reason}
  defp error_status(reason), do: {:internal_server_error, inspect(reason)}

  defp release_json(%Release{} = r) do
    Map.take(r, [
      :id,
      :status,
      :watermark,
      :items_hash,
      :counts,
      :check_results,
      :check_set_version,
      :sample_seed,
      :drafted_by_login,
      :approved_by_login,
      :approved_at,
      :rejected_by_login,
      :rejected_at,
      :published_at,
      :error,
      :rolled_back_at,
      :rolled_back_by_login,
      :inserted_at,
      :updated_at
    ])
  end

  defp sample_json(sample) do
    Map.new(sample, fn {table, entries} ->
      {table,
       Enum.map(entries, fn %{item: item, before: before} ->
         %{row_id: item.row_id, op: item.op, row: item.row, before: before}
       end)}
    end)
  end

  defp hold_json(%ReleaseHold{} = h) do
    Map.take(h, [
      :id,
      :source_table,
      :row_id,
      :status,
      :release_id,
      :released_in_id,
      :cleared_by_login,
      :cleared_at,
      :inserted_at
    ])
  end
end
