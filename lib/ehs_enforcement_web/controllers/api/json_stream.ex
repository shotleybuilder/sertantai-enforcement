defmodule EhsEnforcementWeb.Api.JsonStream do
  @moduledoc """
  Streams a JSON body a chunk of rows at a time (session 2026-12-04, HTTP loads),
  so a response never holds a whole table.

  The body is `prefix`, the rows of every chunk joined by `,`, then `suffix`.
  `finish` runs after the last chunk and before the suffix. A failure in a
  chunk or in `finish` is logged and re-raised: the chunked response is never
  terminated, so the client gets a network error and caches nothing (D3). A
  client that has gone away just ends the stream.
  """

  import Plug.Conn, only: [chunk: 2, put_resp_content_type: 2, send_chunked: 2]

  require Logger

  @spec send(Plug.Conn.t(), iodata(), Enumerable.t(), iodata(), (-> :ok)) :: Plug.Conn.t()
  def send(conn, prefix, chunks, suffix, finish \\ fn -> :ok end) do
    conn = conn |> put_resp_content_type("application/json") |> send_chunked(200)

    try do
      conn = write!(conn, prefix)

      {conn, _first?} =
        Enum.reduce(chunks, {conn, true}, fn rows, {conn, first?} ->
          body = rows |> Enum.map(&Jason.encode_to_iodata!/1) |> Enum.intersperse(",")
          {write!(conn, if(first?, do: body, else: [",", body])), false}
        end)

      :ok = finish.()
      write!(conn, suffix)
    rescue
      error ->
        Logger.error("json stream aborted: #{Exception.message(error)}")
        reraise error, __STACKTRACE__
    catch
      :closed -> conn
    end
  end

  defp write!(conn, data) do
    case chunk(conn, data) do
      {:ok, conn} -> conn
      {:error, _closed} -> throw(:closed)
    end
  end
end
