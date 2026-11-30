defmodule EhsEnforcementWeb.Api.ElectricProxyController do
  @moduledoc """
  `GET /api/electric/v1/shape`: the only way to Electric's shape API
  (admin-production-split.md step 7, D1/D2; #15). It runs behind the read
  pipeline, so the tenant image needs a signed-in tenant and the admin image
  its admin actor.

  The proxy owns what may be asked; Electric's parser owns the `where`:
  - `table` must be exactly one of the published tables (`@tables`);
  - `where`, when present, is at most 2,000 bytes and has no `;`;
  - only the params the Electric client sends are forwarded (`@params`, plus
    `params[n]`); anything else, `secret` and `api_secret` included, is dropped;
  - the server's `ELECTRIC_SECRET` is added for Electric, which refuses requests
    without it. The upstream URL (which carries it) is never logged or returned.

  Published data is the same for every signed-in user, so a `where` can only
  narrow a table the user may read in full. Electric's DB role reads only
  `public`, and its parser accepts a single-table expression (subqueries are
  off unless `ELECTRIC_FEATURE_FLAGS` enables them).

  The body streams through in chunks, as Electric sends it (legal's
  `ElectricProxyController` pattern). Forwarded headers: `electric-*`,
  `content-type`, `etag`, and `cache-control` with `public` made `private`,
  plus `vary: cookie, authorization`, since the response sits behind a session.
  """
  use EhsEnforcementWeb, :controller

  require Logger

  @tables ~w(cases notices offenders offences legislation agencies)
  @params ~w(table where columns offset handle live cursor replica expired_handle log live_sse)
  @max_where_bytes 2_000

  def shape(conn, _params) do
    pairs = URI.query_decoder(conn.query_string) |> Enum.to_list()

    with :ok <- validate(pairs),
         {:ok, upstream} <- upstream_url(pairs) do
      proxy(conn, upstream)
    else
      {:error, :not_configured} -> bad_gateway(conn)
      {:error, reason} -> bad_request(conn, reason)
    end
  end

  # --- validation ------------------------------------------------------------

  defp validate(pairs) do
    tables = for {"table", value} <- pairs, do: value
    wheres = for {"where", value} <- pairs, do: value

    cond do
      tables == [] -> {:error, "table is required"}
      length(tables) > 1 or hd(tables) not in @tables -> {:error, "table not allowed"}
      length(wheres) > 1 -> {:error, "one where only"}
      Enum.any?(wheres, &(byte_size(&1) > @max_where_bytes)) -> {:error, "where too long"}
      Enum.any?(wheres, &String.contains?(&1, ";")) -> {:error, "where not allowed"}
      true -> :ok
    end
  end

  defp forwarded?({key, _value}), do: key in @params or Regex.match?(~r/\Aparams\[\d+\]\z/, key)

  defp upstream_url(pairs) do
    url = Application.get_env(:ehs_enforcement, :electric_url)
    secret = Application.get_env(:ehs_enforcement, :electric_secret)

    if is_binary(url) and is_binary(secret) do
      query = pairs |> Enum.filter(&forwarded?/1) |> Kernel.++([{"secret", secret}])
      {:ok, "#{url}/v1/shape?" <> URI.encode_query(query)}
    else
      {:error, :not_configured}
    end
  end

  # --- proxying --------------------------------------------------------------

  defp proxy(conn, upstream) do
    ref = make_ref()

    into = fn {:data, data}, {req, resp} ->
      chunked = Process.get(ref) || conn |> put_headers(resp) |> send_chunked(resp.status)

      case chunk(chunked, data) do
        {:ok, chunked} ->
          Process.put(ref, chunked)
          {:cont, {req, resp}}

        {:error, _closed} ->
          {:halt, {req, resp}}
      end
    end

    result =
      Req.get(upstream,
        decode_body: false,
        redirect: false,
        retry: false,
        receive_timeout: 60_000,
        into: into,
        plug: Application.get_env(:ehs_enforcement, :electric_req_plug)
      )

    respond(conn, Process.delete(ref), result)
  rescue
    # The client went away mid long-poll: expected for live shapes.
    Bandit.TransportError -> %{conn | state: :sent}
  end

  # Streamed at least one chunk: the response is already under way.
  defp respond(_conn, %Plug.Conn{} = chunked, _result), do: chunked

  # No body (an empty long-poll, a 204, a 304): relay the status and headers.
  defp respond(conn, nil, {:ok, resp}) do
    conn |> put_headers(resp) |> send_resp(resp.status, "")
  rescue
    Bandit.TransportError -> %{conn | state: :sent}
  end

  defp respond(conn, nil, {:error, error}) do
    Logger.warning("Electric proxy upstream error: #{inspect(error.__struct__)}")
    bad_gateway(conn)
  end

  defp put_headers(conn, resp) do
    conn =
      Enum.reduce(resp.headers, conn, fn {name, [value | _]}, acc ->
        case name do
          "electric-" <> _ -> put_resp_header(acc, name, value)
          "content-type" -> put_resp_header(acc, name, value)
          "etag" -> put_resp_header(acc, name, value)
          "cache-control" -> put_resp_header(acc, name, private(value))
          _ -> acc
        end
      end)

    put_resp_header(conn, "vary", "cookie, authorization")
  end

  defp private(cache_control), do: String.replace(cache_control, "public", "private")

  defp bad_request(conn, reason) do
    conn |> put_status(400) |> json(%{success: false, error: reason})
  end

  defp bad_gateway(conn) do
    conn |> put_status(502) |> json(%{success: false, error: "electric unavailable"})
  end
end
