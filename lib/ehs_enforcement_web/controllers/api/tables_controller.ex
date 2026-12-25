defmodule EhsEnforcementWeb.Api.TablesController do
  @moduledoc """
  `GET /api/tables/:table`: a whole published table as one JSON array of rows
  (session 2026-12-04, HTTP loads; it replaces the old shape proxy).

  Only the small tables are served whole: cases, offenders, offences and
  legislation. Notices is progressive (`GET /api/notices`), and agencies use
  `GET /api/agencies`. Each row is every attribute of the resource, read with
  the image's own read action and actor, a chunk at a time
  (`Releases.Chunks`), so archived rows are left out and no table is held in
  memory. Caching is `ReleaseTag`'s.
  """

  use EhsEnforcementWeb, :controller

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases.Chunks
  alias EhsEnforcementWeb.Api.{JsonStream, ReleaseTag}

  @tables %{
    "cases" => Enforcement.Case,
    "offenders" => Enforcement.Offender,
    "offences" => Enforcement.Offence,
    "legislation" => Enforcement.Legislation
  }

  def show(conn, %{"table" => table}) do
    case Map.fetch(@tables, table) do
      {:ok, resource} -> send_table(conn, resource)
      :error -> conn |> put_status(:not_found) |> json(%{error: "unknown table"})
    end
  end

  defp send_table(conn, resource) do
    actor = Ash.PlugHelpers.get_actor(conn)

    case ReleaseTag.check(conn, actor) do
      {:not_modified, conn} ->
        conn

      {:ok, conn, tag} ->
        chunks =
          resource
          |> Ash.Query.for_read(:read, %{}, actor: actor)
          |> Ash.Query.load(aggregate_names(resource))
          |> Chunks.stream(:id, chunk_size())
          |> Stream.map(&rows(&1, resource))

        JsonStream.send(conn, "[", chunks, "]", fn -> ReleaseTag.unchanged!(actor, tag) end)
    end
  end

  @doc """
  Records as maps of every attribute and aggregate, as the SPA reads them. Of
  the served tables only offenders has aggregates: its totals.
  """
  @spec rows([struct()], module()) :: [map()]
  def rows(records, resource) do
    names =
      Enum.map(Ash.Resource.Info.attributes(resource), & &1.name) ++ aggregate_names(resource)

    Enum.map(records, &Map.take(&1, names))
  end

  defp aggregate_names(resource),
    do: resource |> Ash.Resource.Info.aggregates() |> Enum.map(& &1.name)

  @doc false
  def chunk_size, do: Application.get_env(:ehs_enforcement, :table_chunk_size, Chunks.size())
end
