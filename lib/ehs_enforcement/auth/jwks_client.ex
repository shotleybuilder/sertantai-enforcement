defmodule EhsEnforcement.Auth.JwksClient do
  @moduledoc """
  Fetches and caches sertantai-auth's signing keys from its JWKS endpoint
  (`<auth_url>/.well-known/jwks.json`), keyed by `kid`
  (admin-production-split.md step 7, #15).

  - `key_for/1` returns the key for a token's `kid`. A kid already held is read
    straight from this process's ETS table, so it never waits on a fetch (code
    review 2026-11-30, finding 1). On a miss it refetches the JWKS once,
    synchronously, at most once per `@refetch_floor`. Misses are serialised
    through this process, so the refetch is single-flight. A kid that is still
    unknown is `{:error, :unknown_kid}`.
  - A fetch is bounded (connect, pool and receive timeouts) to stay under the
    caller's `@call_timeout`.
  - The JWKS is also refreshed every hour, on one timer (a new schedule
    cancels the previous one). A failed fetch keeps the keys already held.
  - With no keys at all (auth unreachable since boot), every lookup fails, so
    `JwtAuth` refuses every token: it fails closed.

  Auth serves one Ed25519 key today (kid = the first 8 characters of the
  base64url SHA-256 of its `x`). Rotation isn't planned, but a kid map with a
  bounded refetch is the consumer behaviour auth expects if it comes.
  """
  use GenServer
  require Logger

  @refresh_interval :timer.hours(1)
  @retry_interval :timer.seconds(30)
  @refetch_floor :timer.seconds(60)
  @call_timeout :timer.seconds(5)
  @fetch_timeout :timer.seconds(2)

  # Client API

  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc "The verification key for `kid`, refetching the JWKS once on a miss."
  @spec key_for(String.t(), GenServer.server()) ::
          {:ok, JOSE.JWK.t()} | {:error, :unknown_kid | :no_keys | :unavailable}
  def key_for(kid, server \\ __MODULE__) when is_binary(kid) do
    case :ets.lookup(table(server), kid) do
      [{^kid, jwk}] -> {:ok, jwk}
      [] -> GenServer.call(server, {:key_for, kid}, @call_timeout)
    end
  rescue
    # No table: the cache isn't running.
    ArgumentError -> {:error, :unavailable}
  catch
    :exit, _ -> {:error, :unavailable}
  end

  @doc "Refetches the JWKS now (and reschedules the hourly refresh)."
  @spec refresh(GenServer.server()) :: :ok
  def refresh(server \\ __MODULE__), do: GenServer.call(server, :refresh, @call_timeout)

  @doc """
  Test only: replaces the held keys with `jwk` under the kid auth would give it
  (nil clears them). See `set_test_keys/2`.
  """
  @spec set_test_key(JOSE.JWK.t() | nil, GenServer.server()) :: :ok
  def set_test_key(jwk, server \\ __MODULE__)
  def set_test_key(nil, server), do: set_test_keys(%{}, server)
  def set_test_key(jwk, server), do: set_test_keys(%{kid_for(jwk) => jwk}, server)

  @doc "Test only: replaces the held keys with a `%{kid => jwk}` map."
  @spec set_test_keys(%{String.t() => JOSE.JWK.t()}, GenServer.server()) :: :ok
  def set_test_keys(keys, server \\ __MODULE__) when is_map(keys),
    do: GenServer.call(server, {:set_keys, keys})

  @doc "The kid sertantai-auth gives an Ed25519 key (`KeyManager.key_id/1`)."
  @spec kid_for(JOSE.JWK.t()) :: String.t()
  def kid_for(jwk) do
    {_, %{"x" => x}} = jwk |> JOSE.JWK.to_public() |> JOSE.JWK.to_map()
    :crypto.hash(:sha256, x) |> Base.url_encode64(padding: false) |> String.slice(0, 8)
  end

  # Server callbacks

  # The ETS table holding a named instance's keys (read by any process).
  defp table(server) when is_atom(server), do: :"#{server}.keys"

  @impl true
  def init(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    _ = :ets.new(table(name), [:named_table, :protected, read_concurrency: true])

    state = %{
      table: table(name),
      keys: %{},
      last_fetch: nil,
      timer: nil,
      auth_url: Keyword.get(opts, :auth_url),
      req_plug: Keyword.get(opts, :req_plug)
    }

    if Application.get_env(:ehs_enforcement, :test_mode, false) and
         not Keyword.get(opts, :fetch_on_start, false) do
      {:ok, state}
    else
      {:ok, state, {:continue, :fetch}}
    end
  end

  @impl true
  def handle_continue(:fetch, state), do: {:noreply, fetch_and_schedule(state)}

  @impl true
  def handle_call({:key_for, kid}, _from, state) do
    case Map.fetch(state.keys, kid) do
      {:ok, jwk} ->
        {:reply, {:ok, jwk}, state}

      :error ->
        state = if refetch_allowed?(state), do: fetch_and_schedule(state), else: state
        {:reply, lookup(state, kid), state}
    end
  end

  def handle_call(:refresh, _from, state), do: {:reply, :ok, fetch_and_schedule(state)}

  def handle_call({:set_keys, keys}, _from, state),
    do: {:reply, :ok, %{put_keys(state, keys) | last_fetch: nil}}

  @impl true
  def handle_info(:fetch, state), do: {:noreply, fetch_and_schedule(%{state | timer: nil})}

  # Internals

  defp lookup(state, kid) do
    case Map.fetch(state.keys, kid) do
      {:ok, jwk} -> {:ok, jwk}
      :error when state.keys == %{} -> {:error, :no_keys}
      :error -> {:error, :unknown_kid}
    end
  end

  defp refetch_allowed?(%{last_fetch: nil}), do: true

  defp refetch_allowed?(%{last_fetch: at}),
    do: System.monotonic_time(:millisecond) - at >= @refetch_floor

  defp fetch_and_schedule(state) do
    state = %{state | last_fetch: System.monotonic_time(:millisecond)}

    case fetch_jwks(state) do
      {:ok, keys} ->
        Logger.info("JWKS fetched: #{map_size(keys)} key(s)")
        schedule(put_keys(state, keys), @refresh_interval)

      {:error, reason} ->
        Logger.warning("JWKS fetch failed (#{inspect(reason)}); keeping the keys held")
        schedule(state, @retry_interval)
    end
  end

  # The held keys, in state and in the ETS table that `key_for/2` reads.
  defp put_keys(state, keys) do
    :ets.delete_all_objects(state.table)
    :ets.insert(state.table, Map.to_list(keys))
    %{state | keys: keys}
  end

  # One timer chain: a new schedule cancels the previous one.
  defp schedule(%{timer: timer} = state, interval) do
    _ = if timer, do: Process.cancel_timer(timer)
    %{state | timer: Process.send_after(self(), :fetch, interval)}
  end

  defp fetch_jwks(state) do
    case state.auth_url || Application.get_env(:ehs_enforcement, :auth_url) do
      nil -> {:error, :auth_url_not_configured}
      auth_url -> request("#{auth_url}/.well-known/jwks.json", state)
    end
  end

  defp request(url, state) do
    plug = state.req_plug || Application.get_env(:ehs_enforcement, :jwks_req_plug)

    opts = [
      # Req 0.7: `finch:` can't be combined with `connect_options:`, so the
      # connect timeout goes in Finch's conn_opts.
      finch: [
        pool_timeout: @fetch_timeout,
        conn_opts: [transport_opts: [timeout: @fetch_timeout]]
      ],
      receive_timeout: @fetch_timeout,
      retry: false,
      plug: plug
    ]

    case Req.get(url, opts) do
      {:ok, %Req.Response{status: 200, body: %{"keys" => keys}}} when is_list(keys) ->
        parse_keys(keys)

      {:ok, %Req.Response{status: status}} ->
        {:error, {:unexpected_status, status}}

      {:error, reason} ->
        {:error, reason}
    end
  rescue
    # A misconfigured or absent test stub raises inside Req; never crash the cache.
    error -> {:error, {:exception, error.__struct__}}
  end

  # Only Ed25519 signing keys that carry a kid.
  defp parse_keys(keys) do
    parsed =
      for %{"kid" => kid, "kty" => "OKP", "crv" => "Ed25519"} = key <- keys,
          is_binary(kid),
          Map.get(key, "use", "sig") == "sig",
          into: %{},
          do: {kid, JOSE.JWK.from_map(key)}

    if parsed == %{}, do: {:error, :no_usable_keys}, else: {:ok, parsed}
  end
end
