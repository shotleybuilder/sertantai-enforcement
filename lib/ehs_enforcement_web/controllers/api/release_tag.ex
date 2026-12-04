defmodule EhsEnforcementWeb.Api.ReleaseTag do
  @moduledoc """
  The cache tag for published data (session 2026-12-04, HTTP loads, D4).

  The published copy changes only when a release publishes, and every publish
  rebuilds the published metrics (`Releases.Apply.refresh_metrics!/0`). So the
  newest `updated_at` among the metrics rows identifies the release a response
  was read from: `"r<microseconds>"`, or `"r0"` before the first publish.

  - **Tenant image:** the response gets that `ETag`, `Cache-Control: private,
    no-cache` and `Vary: cookie, authorization`. A matching `If-None-Match`
    (weak comparison, so nginx's gzip `W/` still matches) is answered 304 before
    any row is read.
  - **Admin image:** `Cache-Control: no-store` and no tag, since `workbench`
    changes with every scrape, not only at a publish.
  """

  import Plug.Conn

  alias EhsEnforcement.Enforcement.Metrics

  @doc "The tag of the published data the actor reads now."
  @spec current(term()) :: String.t()
  def current(actor) do
    Metrics
    |> Ash.Query.for_read(:read, %{}, actor: actor)
    |> Ash.Query.sort(updated_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one!()
    |> case do
      nil -> "r0"
      %{updated_at: at} -> "r#{DateTime.to_unix(at, :microsecond)}"
    end
  end

  @doc """
  Sets the cache headers. Returns `{:not_modified, conn}` (304 already sent)
  or `{:ok, conn, tag}`, where `tag` is nil in the admin image.
  """
  @spec check(Plug.Conn.t(), term()) ::
          {:not_modified, Plug.Conn.t()} | {:ok, Plug.Conn.t(), String.t() | nil}
  def check(conn, actor) do
    if EhsEnforcement.Role.tenant?() do
      tag = current(actor)

      conn =
        conn
        |> put_resp_header("etag", ~s("#{tag}"))
        |> put_resp_header("cache-control", "private, no-cache")
        |> put_resp_header("vary", "cookie, authorization")

      if matches?(conn, tag),
        do: {:not_modified, send_resp(conn, 304, "")},
        else: {:ok, conn, tag}
    else
      {:ok, put_resp_header(conn, "cache-control", "no-store"), nil}
    end
  end

  @doc """
  Raises if a publish happened since `tag` was read, so a streamed body that
  might mix two releases is aborted (D3). A nil tag (admin) is never checked.
  """
  @spec unchanged!(term(), String.t() | nil) :: :ok
  def unchanged!(_actor, nil), do: :ok

  def unchanged!(actor, tag) do
    if current(actor) == tag, do: :ok, else: raise("a release published during the response")
  end

  defp matches?(conn, tag) do
    conn
    |> get_req_header("if-none-match")
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.map(&normalise/1)
    |> Enum.any?(&(&1 == tag or &1 == "*"))
  end

  defp normalise(value) do
    value |> String.trim() |> String.replace_prefix("W/", "") |> String.trim("\"")
  end
end
