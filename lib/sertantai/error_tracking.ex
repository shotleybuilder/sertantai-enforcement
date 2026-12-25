defmodule Sertantai.ErrorTracking do
  @moduledoc """
  Scrubbing for error reports sent to GlitchTip (Sentry-compatible).

  Fleet master: `sertantai-hub/devkit/errors/error_tracking.ex`. Each repo keeps
  an identical copy at `lib/sertantai/error_tracking.ex` (checked by
  `devkit/drift.sh`, column ERRORS); change the master, never a copy.

  Error reports leave the server, so they carry no credentials, no email and no
  client IP (nor the forwarding headers that hold it). Two layers:

  - `plug_context_opts/0`, for `Sentry.PlugContext`: request bodies and query
    strings lose every sensitive key (`sensitive_key?/1`), headers lose the
    auth header, cookies and the client-IP headers, and no remote address is read.
  - `before_send/1`, for `config :sentry, before_send: {Sertantai.ErrorTracking,
    :before_send}`: the event's text (the message, exception values, `extra` and
    breadcrumbs) has email-, JWT- and API-key-shaped strings redacted (`redact_text/1`),
    because `Logger.error` text and `inspect/1` of an error can hold them.
  """

  alias Plug.Conn
  alias Sentry.Interfaces.{Breadcrumb, Message}
  alias Sentry.PlugContext

  @scrubbed "*********"
  # nginx passes the client IP in these
  @client_ip_headers ~w(x-forwarded-for x-real-ip forwarded)
  # Masked by exact (downcased) name; any key ending in password or token is too.
  @sensitive_keys ~w(passwd jwt code secret confirm backup_code code_verifier state email)
  @sensitive_suffixes ~w(password token)

  @email ~r/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/
  @jwt ~r/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]*)?/
  # A fleet API key (hub docs/api-keys.md §2): sk_sert_<id>_<secret>.
  @api_key ~r/sk_sert_[A-Za-z0-9_]+/

  @doc "Options for `Sentry.PlugContext` in the endpoint."
  @spec plug_context_opts() :: keyword()
  def plug_context_opts do
    [
      body_scrubber: {__MODULE__, :scrub_body},
      header_scrubber: {__MODULE__, :scrub_headers},
      url_scrubber: {__MODULE__, :scrub_url},
      remote_address_reader: {__MODULE__, :no_remote_address}
    ]
  end

  @doc "Whether a param or field name holds a credential or an email."
  @spec sensitive_key?(String.t() | atom()) :: boolean()
  def sensitive_key?(key) when is_atom(key), do: sensitive_key?(Atom.to_string(key))

  def sensitive_key?(key) when is_binary(key) do
    key = String.downcase(key)
    key in @sensitive_keys or String.ends_with?(key, @sensitive_suffixes)
  end

  @spec scrub_body(Conn.t()) :: map()
  def scrub_body(conn), do: conn |> PlugContext.default_body_scrubber() |> scrub_map()

  @spec scrub_headers(Conn.t()) :: map()
  def scrub_headers(conn),
    do: conn |> PlugContext.default_header_scrubber() |> Map.drop(@client_ip_headers)

  @spec scrub_url(Conn.t()) :: String.t()
  def scrub_url(conn) do
    base = Conn.request_url(%{conn | query_string: ""})

    case conn.query_string do
      "" -> base
      query -> base <> "?" <> (query |> URI.decode_query() |> scrub_map() |> URI.encode_query())
    end
  end

  @spec no_remote_address(Conn.t()) :: nil
  def no_remote_address(_conn), do: nil

  @doc "Replace API-key-, JWT- and email-shaped substrings with `[api_key]`, `[jwt]` and `[email]`."
  @spec redact_text(term()) :: term()
  def redact_text(text) when is_binary(text) do
    text
    |> String.replace(@api_key, "[api_key]")
    |> String.replace(@jwt, "[jwt]")
    |> String.replace(@email, "[email]")
  end

  def redact_text(other), do: other

  @doc """
  The `:before_send` callback: redacts the event's text and masks sensitive keys
  in `extra` and breadcrumb data. It never drops an event, and anything that
  isn't a `Sentry.Event` (a transaction) passes through.
  """
  @spec before_send(struct()) :: struct()
  def before_send(%Sentry.Event{} = event) do
    %{
      event
      | message: redact_message(event.message),
        exception: Enum.map(event.exception || [], &redact_exception/1),
        extra: redact_deep(event.extra),
        breadcrumbs: Enum.map(event.breadcrumbs || [], &redact_breadcrumb/1)
    }
  end

  def before_send(other), do: other

  defp redact_message(%Message{} = m) do
    %{
      m
      | message: redact_text(m.message),
        formatted: redact_text(m.formatted),
        params: redact_deep(m.params)
    }
  end

  defp redact_message(other), do: other

  defp redact_exception(%{value: value} = exception), do: %{exception | value: redact_text(value)}
  defp redact_exception(other), do: other

  defp redact_breadcrumb(%Breadcrumb{} = crumb),
    do: %{crumb | message: redact_text(crumb.message), data: redact_deep(crumb.data)}

  defp redact_breadcrumb(%{} = crumb) when not is_struct(crumb), do: redact_deep(crumb)
  defp redact_breadcrumb(other), do: other

  # Strings redacted, sensitive keys masked, through plain maps and lists.
  defp redact_deep(%_{} = struct), do: struct

  defp redact_deep(map) when is_map(map) do
    Map.new(map, fn {key, value} ->
      if (is_binary(key) or is_atom(key)) and sensitive_key?(key),
        do: {key, @scrubbed},
        else: {key, redact_deep(value)}
    end)
  end

  defp redact_deep(list) when is_list(list), do: Enum.map(list, &redact_deep/1)
  defp redact_deep(value), do: redact_text(value)

  defp scrub_map(%_{} = struct), do: struct

  defp scrub_map(map) when is_map(map) do
    Map.new(map, fn
      {key, value} when is_binary(key) ->
        if sensitive_key?(key),
          do: {key, @scrubbed},
          else: {key, scrub_map(value)}

      {key, value} ->
        {key, scrub_map(value)}
    end)
  end

  defp scrub_map(list) when is_list(list), do: Enum.map(list, &scrub_map/1)
  defp scrub_map(value), do: value
end
