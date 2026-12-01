defmodule EhsEnforcementWeb.Plugs.JwtAuth do
  @moduledoc """
  Verifies a sertantai-auth session token and sets the tenant actor
  (admin-production-split.md step 7, #15; auth's "Session contract"). Runs
  after `EhsEnforcementWeb.LoadFromCookie`, in the tenant image's `:tenant_api`
  pipeline. Every failure is a 401 `{"success": false, "error": "unauthorized"}`,
  logged with its reason only, never the token: it fails closed.

  The checks, in order:
  - an `Authorization: Bearer <token>` header (anything else is refused);
  - a `kid` in the protected header, whose key `JwksClient.key_for/1` holds
    or finds in one bounded refetch;
  - an EdDSA signature by that key (`verify_strict`, so `none` and HS256 fail);
  - `exp` an integer and in the future, with no leeway;
  - `nbf`, when present, an integer no more than 60 s in the future;
  - `iss` starting with `:jwt_issuer_prefix` ("AshAuthentication"; the version
    after it changes with the library, so it's never compared exactly);
  - no `act` and no `purpose` claim (magic-link, confirmation and socket
    tokens carry them; session tokens never do);
  - `aud` equal to `:jwt_audience`, only when that is set. It's nil until
    auth#23: today `aud` is the library's version range, not an audience;
  - `sub`, `org_id` and `role` valid (`EhsEnforcement.Tenant.Actor.from_claims/1`).

  On success: the Ash actor is the `Tenant.Actor`, and the assigns
  `:current_tenant_sub` and `:session_claims` (for `GET /api/session`) are set.
  """

  import Plug.Conn
  require Logger

  alias EhsEnforcement.Auth.JwksClient
  alias EhsEnforcement.Tenant.Actor

  @nbf_leeway 60
  @session_fields ~w(sub org_id role name email org_name)

  def init(opts), do: opts

  def call(conn, _opts) do
    with {:ok, token} <- bearer(conn),
         {:ok, claims} <- verify(token),
         {:ok, actor} <- Actor.from_claims(claims) do
      # Error reports (#25) carry the pseudonymous user and org IDs, never the
      # email or the token.
      Sentry.Context.set_user_context(%{id: actor.sub})
      Sentry.Context.set_tags_context(%{organization_id: actor.org_id})

      conn
      |> Ash.PlugHelpers.set_actor(actor)
      |> assign(:current_tenant_sub, actor.sub)
      |> assign(:session_claims, session_claims(claims, actor))
    else
      {:error, reason} ->
        Logger.warning("Tenant token refused: #{inspect(reason)}")

        conn
        |> put_resp_content_type("application/json")
        |> send_resp(401, Jason.encode!(%{success: false, error: "unauthorized"}))
        |> halt()
    end
  end

  defp bearer(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] when token != "" -> {:ok, token}
      [] -> {:error, :no_token}
      _ -> {:error, :bad_authorization_header}
    end
  end

  defp verify(token) do
    with {:ok, kid} <- kid(token),
         {:ok, jwk} <- JwksClient.key_for(kid),
         {:ok, claims} <- verify_signature(jwk, token) do
      validate(claims, System.system_time(:second))
    end
  end

  defp kid(token) do
    case JOSE.JWT.peek_protected(token) do
      %JOSE.JWS{fields: %{"kid" => kid}} when is_binary(kid) and kid != "" -> {:ok, kid}
      _ -> {:error, :no_kid}
    end
  rescue
    _ -> {:error, :malformed}
  end

  defp verify_signature(jwk, token) do
    case JOSE.JWT.verify_strict(jwk, ["EdDSA"], token) do
      {true, %JOSE.JWT{fields: claims}, _jws} -> {:ok, claims}
      _ -> {:error, :bad_signature}
    end
  rescue
    _ -> {:error, :malformed}
  end

  defp validate(claims, now) do
    cond do
      not is_integer(claims["exp"]) -> {:error, :no_exp}
      claims["exp"] <= now -> {:error, :expired}
      not nbf_ok?(claims["nbf"], now) -> {:error, :not_yet_valid}
      not issuer_ok?(claims["iss"]) -> {:error, :bad_issuer}
      Map.has_key?(claims, "act") -> {:error, :not_a_session_token}
      Map.has_key?(claims, "purpose") -> {:error, :not_a_session_token}
      not audience_ok?(claims["aud"]) -> {:error, :bad_audience}
      true -> {:ok, claims}
    end
  end

  defp nbf_ok?(nil, _now), do: true
  defp nbf_ok?(nbf, now) when is_integer(nbf), do: nbf <= now + @nbf_leeway
  defp nbf_ok?(_nbf, _now), do: false

  defp issuer_ok?(iss) when is_binary(iss),
    do: String.starts_with?(iss, Application.get_env(:ehs_enforcement, :jwt_issuer_prefix))

  defp issuer_ok?(_iss), do: false

  defp audience_ok?(aud) do
    case Application.get_env(:ehs_enforcement, :jwt_audience) do
      nil -> true
      expected -> aud == expected
    end
  end

  defp session_claims(claims, actor) do
    claims
    |> Map.take(@session_fields)
    |> Map.merge(%{"sub" => actor.sub, "org_id" => actor.org_id})
  end
end
