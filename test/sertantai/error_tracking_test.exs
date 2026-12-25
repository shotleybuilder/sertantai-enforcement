defmodule Sertantai.ErrorTrackingTest do
  # Fleet master: sertantai-hub/devkit/errors/error_tracking_test.exs. Each repo
  # keeps an identical copy at test/sertantai/error_tracking_test.exs. The test
  # of a real request (user and org context, no token in the report) is the
  # repo's own, because it needs the repo's endpoint and auth.
  use ExUnit.Case, async: true

  alias Plug.{Conn, Parsers, Test}
  alias Sentry.Interfaces.{Breadcrumb, Message}
  alias Sentry.Interfaces.Exception, as: SentryException
  alias Sertantai.ErrorTracking

  @token "eyJhbGci.secret"

  test "token-like query params are masked, others kept" do
    conn = Test.conn(:get, "/auth/callback?token=#{@token}&next=%2Fbrowse&code=abc")
    url = ErrorTracking.scrub_url(conn)

    refute url =~ "eyJhbGci"
    refute url =~ "abc"
    assert URI.decode_query(URI.parse(url).query)["next"] == "/browse"
  end

  test "a URL without a query is unchanged" do
    assert ErrorTracking.scrub_url(Test.conn(:get, "/api/x")) ==
             "http://www.example.com/api/x"
  end

  test "nested body params are masked" do
    conn =
      :post
      |> Test.conn("/api/x", %{
        "profile" => %{"access_token" => "t0k", "sector" => "defence"},
        "items" => [%{"Refresh_Token" => "r1"}]
      })
      |> Parsers.call(Parsers.init(parsers: [:urlencoded], pass: ["*/*"]))

    body = ErrorTracking.scrub_body(conn)

    assert body["profile"]["sector"] == "defence"
    refute inspect(body) =~ "t0k"
    refute inspect(body) =~ "r1"
  end

  test "headers lose the auth header, cookies and the client IP" do
    conn =
      Test.conn(:get, "/api/x")
      |> Conn.put_req_header("authorization", "Bearer " <> @token)
      |> Conn.put_req_header("cookie", "sertantai_token=" <> @token)
      |> Conn.put_req_header("x-forwarded-for", "203.0.113.7")
      |> Conn.put_req_header("x-real-ip", "203.0.113.7")
      |> Conn.put_req_header("forwarded", "for=203.0.113.7")
      |> Conn.put_req_header("user-agent", "ua")

    headers = ErrorTracking.scrub_headers(conn)

    assert headers["user-agent"] == "ua"
    refute inspect(headers) =~ @token
    refute inspect(headers) =~ "203.0.113.7"
  end

  test "no remote address is read" do
    assert ErrorTracking.no_remote_address(Test.conn(:get, "/")) == nil
  end

  # auth's credential params (hub#39): each must be masked in a body and a query.
  @auth_keys ~w(current_password new_password confirm session_token backup_code code_verifier state passwd)

  test "auth's credential keys are masked in the query" do
    query = Enum.map_join(@auth_keys, "&", &"#{&1}=v-#{&1}") <> "&next=%2Fbrowse"
    url = ErrorTracking.scrub_url(Test.conn(:get, "/api/x?" <> query))
    params = URI.decode_query(URI.parse(url).query)

    for key <- @auth_keys, do: refute(params[key] =~ "v-", "#{key} was not masked")
    assert params["next"] == "/browse"
  end

  test "auth's credential keys and the nested user email are masked in the body" do
    params =
      @auth_keys
      |> Map.new(&{&1, "v-#{&1}"})
      |> Map.put("user", %{"email" => "someone@example.com", "name" => "Ada"})

    conn =
      :post
      |> Test.conn("/api/x", params)
      |> Parsers.call(Parsers.init(parsers: [:urlencoded], pass: ["*/*"]))

    body = ErrorTracking.scrub_body(conn)

    refute inspect(body) =~ "v-"
    refute inspect(body) =~ "someone@example.com"
    assert body["user"]["name"] == "Ada"
  end

  test "the key rule: suffixes, exact names, case, and ordinary keys" do
    for key <- ~w(Password reset_token EMAIL code jwt secret),
        do: assert(ErrorTracking.sensitive_key?(key))

    for key <- ~w(next sector tokens_used passwords_policy codec),
        do: refute(ErrorTracking.sensitive_key?(key))

    assert ErrorTracking.sensitive_key?(:new_password)
  end

  @jwt3 "eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl"

  test "redact_text replaces emails and JWTs and keeps the rest" do
    assert ErrorTracking.redact_text("user a.b+c@example.co.uk failed: #{@jwt3} expired") ==
             "user [email] failed: [jwt] expired"

    assert ErrorTracking.redact_text("plain text, no data") == "plain text, no data"
    assert ErrorTracking.redact_text(nil) == nil
  end

  @api_key "sk_sert_abcdefgh2345_" <> String.duplicate("0f", 32)

  test "redact_text replaces a fleet API key, whole" do
    assert ErrorTracking.redact_text("exchange failed for #{@api_key}.") ==
             "exchange failed for [api_key]."

    assert ErrorTracking.redact_text("Bearer #{@api_key}") == "Bearer [api_key]"
    assert ErrorTracking.redact_text("sk_sert is a prefix") == "sk_sert is a prefix"
  end

  test "before_send redacts the message, exception values, extra and breadcrumbs" do
    event = %Sentry.Event{
      event_id: "x",
      timestamp: "t",
      message: %Message{
        message: "sign-in failed for %s",
        formatted: "sign-in failed for someone@example.com with #{@api_key}",
        params: ["someone@example.com"]
      },
      exception: [
        %SentryException{
          type: "Ash.Error.Invalid",
          value: "email: someone@example.com, token #{@jwt3}, key #{@api_key}"
        }
      ],
      extra: %{"reason" => "for someone@example.com", "session_token" => "abc", "count" => 3},
      breadcrumbs: [
        %Breadcrumb{
          message: "GET /x?t=#{@jwt3} #{@api_key}",
          data: %{"to" => "someone@example.com"}
        },
        %{message: "plain someone@example.com", data: %{code: "123"}}
      ]
    }

    out = ErrorTracking.before_send(event)
    text = inspect(Map.take(out, [:message, :exception, :extra, :breadcrumbs]))

    refute text =~ "someone@example.com"
    refute text =~ "eyJ"
    refute text =~ "sk_sert_"
    refute text =~ "abc"
    refute text =~ "\"123\""
    assert out.message.formatted == "sign-in failed for [email] with [api_key]"
    assert hd(out.exception).type == "Ash.Error.Invalid"
    assert out.extra["count"] == 3
    assert out.event_id == "x"
  end

  test "before_send passes an empty event and a non-event through" do
    event = %Sentry.Event{
      event_id: "x",
      timestamp: "t",
      message: nil,
      exception: [],
      breadcrumbs: []
    }

    assert ErrorTracking.before_send(event) == event
    assert ErrorTracking.before_send(%{not: :an_event}) == %{not: :an_event}
  end

  test "the endpoint options name every scrubber" do
    opts = ErrorTracking.plug_context_opts()

    for key <- [:body_scrubber, :header_scrubber, :url_scrubber, :remote_address_reader] do
      assert {ErrorTracking, _fun} = opts[key]
    end
  end
end
