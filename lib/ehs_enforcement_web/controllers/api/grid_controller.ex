defmodule EhsEnforcementWeb.Api.GridController do
  @moduledoc """
  The list grids over GridLite's HTTP protocol (svelte-gridlite-kit#70;
  the contract is `packages/http/README.md` in the kit):
  `GET /api/grid/:grid/:kind?d=<descriptor>`. Ported from
  sertantai-compliance's `GridController` (2026-12-28).

  - `:grid` is a `Grid.Registry` name (`cases`, `notices`, `offenders`,
    `offences`, `legislation`).
  - `:kind` is `flat`, `count`, `groupSummary`, `groupCount`, `groupDetail`,
    `distinct`, `range` or `introspect`, or enforcement's own `totals`: the
    count and the spec's sums over the rows a descriptor selects (session
    2026-12-28, grid totals).
  - `d` is the descriptor: JSON, base64url without padding.

  **Access.** The grid runs raw SQL (`Grid.Query`), so no Ash policy sees it.
  This controller checks the actor itself, as the policies would: the tenant
  image needs a `Tenant.Actor` (the hub session, set by `JwtAuth`), the admin
  image an `Admin.Actor`. Anything else is 401. The role's `search_path`
  picks the schema: the tenant reads only `public`, the published copy.

  **Caching.** In the tenant image the `ETag` is the release
  (`ReleaseTag.current/1`) plus a hash of the request, with `Cache-Control:
  private, no-cache`; a matching `If-None-Match` is 304. The admin image
  sends `no-store`, as `ReleaseTag` does. Errors are `no-store`.
  """
  use EhsEnforcementWeb, :controller

  require Logger

  alias EhsEnforcement.Admin.Actor, as: AdminActor
  alias EhsEnforcement.Grid.{Error, Query, Registry, Spec}
  alias EhsEnforcement.Tenant.Actor, as: TenantActor
  alias EhsEnforcementWeb.Api.ReleaseTag

  @doc """
  Answers one grid query: rows and fields, a count, distinct values, a
  numeric range or the grid's columns, as the GridLite protocol defines.
  """
  def show(conn, %{"grid" => grid, "kind" => kind} = params) do
    actor = Ash.PlugHelpers.get_actor(conn)

    with true <- allowed?(actor) || :unauthorized,
         {:ok, spec} <- Registry.fetch(grid),
         true <- Query.kind?(kind) do
      d = if kind == "introspect", do: "", else: params["d"] || ""
      cached(conn, spec, kind, d, params["d"], actor)
    else
      :unauthorized -> error(conn, 401, "unauthorized", "Sign in to read this grid")
      _ -> error(conn, 404, "not_found", "No grid #{inspect(grid)} or kind #{inspect(kind)}")
    end
  rescue
    e ->
      Logger.error("grid query failed: " <> Exception.format(:error, e, __STACKTRACE__))
      error(conn, 500, "internal", "Internal error")
  end

  defp allowed?(%TenantActor{}), do: EhsEnforcement.Role.tenant?()
  defp allowed?(%AdminActor{}), do: EhsEnforcement.Role.admin?()
  defp allowed?(_), do: false

  defp cached(conn, spec, kind, d, raw_d, actor) do
    if EhsEnforcement.Role.tenant?() do
      etag = etag(data_version(spec, actor), kind, d)

      conn =
        conn
        |> put_resp_header("etag", etag)
        |> put_resp_header("cache-control", "private, no-cache")
        |> put_resp_header("vary", "cookie, authorization")

      if etag_match?(conn, etag),
        do: send_resp(conn, 304, ""),
        else: answer(conn, spec, kind, raw_d)
    else
      conn |> put_resp_header("cache-control", "no-store") |> answer(spec, kind, raw_d)
    end
  end

  defp data_version(%Spec{data_version: :release}, actor), do: ReleaseTag.current(actor)
  defp data_version(%Spec{data_version: v}, _actor), do: v

  defp answer(conn, spec, kind, d) do
    case Query.run(spec, kind, d) do
      {:ok, body} ->
        json(conn, body)

      {:error, %Error{code: code, message: message}} ->
        error(conn, 400, Atom.to_string(code), message)
    end
  end

  @doc false
  def etag(version, kind, d) do
    hash =
      :crypto.hash(:sha256, kind <> "\n" <> d)
      |> Base.encode16(case: :lower)
      |> binary_part(0, 16)

    ~s("#{version}-#{hash}")
  end

  # Weak comparison, so nginx's gzip `W/` still matches (as `ReleaseTag`).
  defp etag_match?(conn, etag) do
    conn
    |> get_req_header("if-none-match")
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.any?(&(&1 |> String.trim() |> String.replace_prefix("W/", "") == etag))
  end

  defp error(conn, status, code, message) do
    conn
    |> delete_resp_header("etag")
    |> delete_resp_header("vary")
    |> put_resp_header("cache-control", "no-store")
    |> put_status(status)
    |> json(%{error: %{code: code, message: message}})
  end
end
