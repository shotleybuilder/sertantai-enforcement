defmodule EhsEnforcementWeb.ErrorReportingTest do
  @moduledoc """
  Error reports to GlitchTip (#25; the hub's `devkit/errors`, modelled on the
  hub's own request test). The scrubbers themselves are tested in
  `test/sertantai/error_tracking_test.exs` (the fleet copy); this proves the
  wiring: the endpoint's scrubbed request context and per-request clear,
  `JwtAuth`'s user and org context, and the configured `before_send`.

  The `:tenant` tests run in both roles; the signed-in one only in the tenant
  build, where `/api/session` and the hub session exist. Installs the global
  JWKS test key, so not async.
  """
  use EhsEnforcementWeb.ConnCase, async: false

  alias EhsEnforcement.TenantSession

  setup do
    Sentry.Test.setup_sentry()
    :ok
  end

  @tag :tenant_only
  test "a report from a signed-in tenant request carries the user and org IDs, no token, email or IP",
       %{conn: conn} do
    TenantSession.install!()
    token = TenantSession.token()

    conn
    |> TenantSession.with_session(token)
    |> put_req_header("authorization", "Bearer " <> token)
    |> put_req_header("x-forwarded-for", "203.0.113.7")
    |> get("/api/session", %{"token" => token})

    # The endpoint ran in this process, so its context applies to the next report.
    Sentry.capture_message("probe")

    assert [event] = Sentry.Test.pop_sentry_reports()
    assert event.user[:id] == TenantSession.user_id()
    assert event.tags[:organization_id] == TenantSession.org_id()
    assert event.release == Mix.Project.config()[:version]

    report = inspect(Sentry.Event.remove_non_payload_keys(event), limit: :infinity)
    refute report =~ token
    refute report =~ "test@example.com"
    refute report =~ "203.0.113.7"
  end

  @tag :tenant
  test "the configured before_send redacts emails and JWTs in the message and exception text" do
    token = TenantSession.token()

    Sentry.capture_message("sign-in failed for someone@example.com with #{token}")

    Sentry.capture_exception(%RuntimeError{message: "invalid user someone@example.com"},
      extra: %{"reason" => "token " <> token}
    )

    assert [message_event, exception_event] = Sentry.Test.pop_sentry_reports()
    assert message_event.message.formatted =~ "sign-in failed for [email] with [jwt]"
    assert hd(exception_event.exception).value == "invalid user [email]"

    # What is sent (Sentry drops original_exception itself), in full: inspect's
    # default limit can cut the output before a leak.
    report =
      inspect(Enum.map([message_event, exception_event], &Sentry.Event.remove_non_payload_keys/1),
        limit: :infinity
      )

    refute report =~ token
    refute report =~ "someone@example.com"
  end

  @tag :tenant
  test "the context is cleared per request, so a later request carries no earlier user",
       %{conn: conn} do
    # As JwtAuth leaves it after a signed-in request in this process.
    Sentry.Context.set_user_context(%{id: TenantSession.user_id()})
    Sentry.Context.set_tags_context(%{organization_id: TenantSession.org_id()})

    get(conn, "/health")
    Sentry.capture_message("probe")

    assert [event] = Sentry.Test.pop_sentry_reports()
    refute event.user[:id]
    refute event.tags[:organization_id]
  end
end
