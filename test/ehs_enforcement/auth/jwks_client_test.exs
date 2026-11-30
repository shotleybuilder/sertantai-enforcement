defmodule EhsEnforcement.Auth.JwksClientTest do
  @moduledoc """
  The JWKS cache (step 7, #15; pass rule 3): keys by kid, one bounded refetch on
  a miss, failures keep the keys held, one timer. Each test runs its own
  instance against its own `Req.Test` stub, so the app's cache is untouched.
  """
  use ExUnit.Case, async: true

  @moduletag :tenant

  alias EhsEnforcement.Auth.JwksClient
  alias EhsEnforcement.TenantSession

  setup context do
    stub = :"jwks_stub_#{context.test}"
    name = :"jwks_client_#{context.test}"

    pid =
      start_supervised!(
        {JwksClient, name: name, auth_url: "http://auth.test", req_plug: {Req.Test, stub}}
      )

    # The owner must hold a stub before it can allow another process to use it.
    Req.Test.stub(stub, fn conn -> Plug.Conn.send_resp(conn, 500, "") end)
    Req.Test.allow(stub, self(), pid)
    %{stub: stub, client: name}
  end

  defp jwk_map(jwk) do
    {_, map} = jwk |> JOSE.JWK.to_public() |> JOSE.JWK.to_map()
    Map.merge(map, %{"kid" => JwksClient.kid_for(jwk), "use" => "sig"})
  end

  # Serves the given keys and reports each fetch to the test.
  defp serve(stub, keys) do
    test = self()

    Req.Test.stub(stub, fn conn ->
      send(test, :fetched)
      Req.Test.json(conn, %{"keys" => Enum.map(keys, &jwk_map/1)})
    end)
  end

  defp fail(stub) do
    test = self()

    Req.Test.stub(stub, fn conn ->
      send(test, :fetched)
      Plug.Conn.send_resp(conn, 503, "down")
    end)
  end

  test "a kid it holds is served with no fetch", %{stub: stub, client: client} do
    serve(stub, [TenantSession.key()])
    :ok = JwksClient.set_test_key(JOSE.JWK.to_public(TenantSession.key()), client)

    assert {:ok, _jwk} = JwksClient.key_for(TenantSession.kid(), client)
    refute_received :fetched
  end

  test "a miss fetches once and finds a new key", %{stub: stub, client: client} do
    serve(stub, [TenantSession.key(), TenantSession.other_key()])
    :ok = JwksClient.set_test_key(JOSE.JWK.to_public(TenantSession.key()), client)

    other_kid = JwksClient.kid_for(TenantSession.other_key())
    assert {:ok, _jwk} = JwksClient.key_for(other_kid, client)
    assert_received :fetched
    refute_received :fetched
  end

  test "a second miss within 60 s doesn't fetch", %{stub: stub, client: client} do
    serve(stub, [TenantSession.key()])

    assert {:error, :unknown_kid} = JwksClient.key_for("nope0001", client)
    assert_received :fetched

    assert {:error, :unknown_kid} = JwksClient.key_for("nope0002", client)
    refute_received :fetched
  end

  test "with no keys and auth unreachable, lookups fail (closed)", %{stub: stub, client: client} do
    fail(stub)

    assert {:error, :no_keys} = JwksClient.key_for(TenantSession.kid(), client)
    assert_received :fetched
  end

  test "a failed refetch keeps the keys held", %{stub: stub, client: client} do
    fail(stub)
    :ok = JwksClient.set_test_key(JOSE.JWK.to_public(TenantSession.key()), client)

    assert {:error, :unknown_kid} = JwksClient.key_for("nope0001", client)
    assert_received :fetched
    assert {:ok, _jwk} = JwksClient.key_for(TenantSession.kid(), client)
  end

  test "only Ed25519 signing keys with a kid are kept", %{stub: stub, client: client} do
    Req.Test.stub(stub, fn conn ->
      Req.Test.json(conn, %{
        "keys" => [
          %{"kty" => "RSA", "kid" => "rsa00001", "n" => "x", "e" => "AQAB"},
          Map.delete(jwk_map(TenantSession.other_key()), "kid"),
          jwk_map(TenantSession.key())
        ]
      })
    end)

    assert {:ok, _jwk} = JwksClient.key_for(TenantSession.kid(), client)
    assert map_size(:sys.get_state(client).keys) == 1
  end

  test "a refresh leaves exactly one timer", %{stub: stub, client: client} do
    serve(stub, [TenantSession.key()])

    :ok = JwksClient.refresh(client)
    first = :sys.get_state(client).timer
    :ok = JwksClient.refresh(client)
    second = :sys.get_state(client).timer

    assert first != second
    assert Process.read_timer(first) == false
    assert is_integer(Process.read_timer(second))
  end

  test "a held kid is served while a fetch is in flight (review finding 1)", %{
    stub: stub,
    client: client
  } do
    :ok = JwksClient.set_test_key(JOSE.JWK.to_public(TenantSession.key()), client)

    Req.Test.stub(stub, fn conn ->
      Process.sleep(1_000)
      Plug.Conn.send_resp(conn, 503, "slow")
    end)

    refreshing = Task.async(fn -> JwksClient.refresh(client) end)
    Process.sleep(50)

    {micros, result} = :timer.tc(fn -> JwksClient.key_for(TenantSession.kid(), client) end)
    assert {:ok, _jwk} = result
    assert micros < 200_000

    Task.await(refreshing)
  end

  test "the kid matches sertantai-auth's KeyManager.key_id/1" do
    {_, %{"x" => x}} = TenantSession.key() |> JOSE.JWK.to_public() |> JOSE.JWK.to_map()

    expected =
      :crypto.hash(:sha256, x) |> Base.url_encode64(padding: false) |> String.slice(0, 8)

    assert TenantSession.kid() == expected
  end
end
