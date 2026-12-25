defmodule EhsEnforcement.TenantSession do
  @moduledoc """
  Test tokens for the tenant image's hub session (step 7, #15). One fixed
  Ed25519 key (from a constant seed), so async tests installing it never race;
  `install!/0` puts it in `JwksClient` under the kid sertantai-auth would give it.

  - `claims/1`: a valid session token's claims, with overrides (`:drop` removes keys);
  - `token/2`: signs claims; opts `:key` (another JWK), `:kid` (`nil` omits the header),
    `:alg` (`"HS256"` signs with an HMAC secret instead);
  - `with_session/2`: a conn carrying a valid token in the `sertantai_token` cookie.
  """
  alias EhsEnforcement.Auth.JwksClient

  @seed :binary.copy(<<7>>, 32)
  @other_seed :binary.copy(<<9>>, 32)

  def key, do: from_seed(@seed)
  def other_key, do: from_seed(@other_seed)
  def kid, do: JwksClient.kid_for(key())

  def install!, do: :ok = JwksClient.set_test_key(JOSE.JWK.to_public(key()))

  def user_id, do: "11111111-1111-4111-8111-111111111111"
  def org_id, do: "22222222-2222-4222-8222-222222222222"

  def claims(overrides \\ %{}) do
    now = System.system_time(:second)
    {drop, overrides} = Map.pop(Map.new(overrides), :drop, [])

    %{
      "sub" => "user?id=" <> user_id(),
      "org_id" => org_id(),
      "role" => "member",
      "org_kind" => "company",
      "tier" => "free",
      "name" => "Test User",
      "email" => "test@example.com",
      "org_name" => "Test Org",
      "apps" => %{},
      "iss" => "AshAuthentication v4.15.1",
      "aud" => "~> 4.15",
      "iat" => now,
      "nbf" => now - 1,
      "exp" => now + 900,
      "jti" => Ecto.UUID.generate()
    }
    |> Map.merge(overrides)
    |> Map.drop(drop)
  end

  def token(claims \\ claims(), opts \\ []) do
    case Keyword.get(opts, :alg, "EdDSA") do
      "HS256" ->
        jwk = JOSE.JWK.from_oct("not-the-auth-key-but-long-enough-0123456789")
        sign(jwk, %{"alg" => "HS256", "kid" => kid()}, claims)

      "EdDSA" ->
        key = Keyword.get(opts, :key, key())
        header = %{"alg" => "EdDSA"}

        header =
          case Keyword.fetch(opts, :kid) do
            {:ok, nil} -> header
            {:ok, kid} -> Map.put(header, "kid", kid)
            :error -> Map.put(header, "kid", JwksClient.kid_for(key))
          end

        sign(key, header, claims)
    end
  end

  @doc "An unsigned `alg: none` token."
  def none_token(claims \\ claims()) do
    enc = &Base.url_encode64(Jason.encode!(&1), padding: false)
    enc.(%{"alg" => "none", "kid" => kid()}) <> "." <> enc.(claims) <> "."
  end

  def with_session(conn, token \\ token()) do
    Phoenix.ConnTest.put_req_cookie(conn, "sertantai_token", token)
  end

  defp sign(jwk, header, claims) do
    {_, token} = jwk |> JOSE.JWT.sign(header, JOSE.JWT.from_map(claims)) |> JOSE.JWS.compact()
    token
  end

  defp from_seed(seed) do
    {pub, priv} = :crypto.generate_key(:eddsa, :ed25519, seed)
    JOSE.JWK.from_okp({:Ed25519, priv <> pub})
  end
end
