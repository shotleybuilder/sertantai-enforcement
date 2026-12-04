defmodule EhsEnforcementWeb.Api.NoticesController do
  use EhsEnforcementWeb, :controller

  alias EhsEnforcement.Enforcement.Notice
  alias EhsEnforcement.Enforcement.Releases.Chunks
  alias EhsEnforcementWeb.Api.{JsonStream, NoticeSearch, ReleaseTag, TablesController}

  @doc """
  Search notices progressively (session 2026-12-04, HTTP loads).

  GET /api/notices?from=&to=&agency=&type=&q=  (filters: `NoticeSearch`)

  Counts the matches first. Over the cap (5,000; `:notices_cap`) the answer is
  `{"count": n, "capped": true, "rows": []}` and no row is read; otherwise
  `{"count": n, "capped": false, "rows": [...]}`, read in one chunk of the cap
  (the count bounds it; a filtered read scans the table, so one read instead of
  several keeps a search under a second).
  Each row is every attribute, as `GET /api/tables/:table` sends them. Caching
  is `ReleaseTag`'s; a bad param is 400.
  """
  def index(conn, params) do
    actor = Ash.PlugHelpers.get_actor(conn)

    with {:ok, filters} <- NoticeSearch.parse(params),
         {:ok, conn, tag} <- ReleaseTag.check(conn, actor) do
      send_matches(conn, NoticeSearch.query(filters, actor), actor, tag)
    else
      {:not_modified, conn} -> conn
      {:error, message} -> conn |> put_status(:bad_request) |> json(%{error: message})
    end
  end

  defp send_matches(conn, query, actor, tag) do
    count = Ash.count!(query)

    cap = cap()

    if count > cap do
      json(conn, %{count: count, capped: true, rows: []})
    else
      chunks =
        query
        |> Chunks.stream(:id, cap)
        |> Stream.map(&TablesController.rows(&1, Notice))

      prefix = [~s({"count":), Integer.to_string(count), ~s(,"capped":false,"rows":[)]
      JsonStream.send(conn, prefix, chunks, "]}", fn -> ReleaseTag.unchanged!(actor, tag) end)
    end
  end

  defp cap, do: Application.get_env(:ehs_enforcement, :notices_cap, 5_000)

  @doc """
  Get a single notice by ID for editing.

  GET /api/notices/:id
  """
  def show(conn, %{"id" => id}) do
    actor = Ash.PlugHelpers.get_actor(conn)

    case Ash.get(Notice, id, actor: actor, load: [:agency, :offender]) do
      {:ok, notice_record} ->
        conn
        |> json(%{
          success: true,
          data: serialize_notice(notice_record)
        })

      {:error, %Ash.Error.Query.NotFound{}} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          success: false,
          error: "Notice not found"
        })

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{
          success: false,
          error: "Failed to load notice",
          details: inspect(reason)
        })
    end
  end

  # Private serialization function

  @doc false
  def serialize_notice(notice_record) do
    %{
      id: notice_record.id,
      regulator_id: notice_record.regulator_id,
      regulator_ref_number: notice_record.regulator_ref_number,
      notice_date: notice_record.notice_date,
      operative_date: notice_record.operative_date,
      compliance_date: notice_record.compliance_date,
      notice_body: notice_record.notice_body,
      offence_action_type: notice_record.offence_action_type,
      offence_action_date: notice_record.offence_action_date,
      url: notice_record.url,
      offence_breaches: notice_record.offence_breaches,
      environmental_impact: notice_record.environmental_impact,
      environmental_receptor: notice_record.environmental_receptor,
      agency_id: notice_record.agency_id,
      offender_id: notice_record.offender_id,
      agency: serialize_agency(notice_record.agency),
      offender: serialize_offender(notice_record.offender),
      inserted_at: notice_record.inserted_at,
      updated_at: notice_record.updated_at
    }
  end

  defp serialize_agency(nil), do: nil

  defp serialize_agency(agency) do
    %{
      id: agency.id,
      code: agency.code,
      name: agency.name
    }
  end

  defp serialize_offender(nil), do: nil

  defp serialize_offender(offender) do
    %{
      id: offender.id,
      name: offender.name
    }
  end
end
