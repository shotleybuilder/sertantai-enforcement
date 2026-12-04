defmodule EhsEnforcementWeb.Api.NoticeSearch do
  @moduledoc """
  The filters of `GET /api/notices` (session 2026-12-04, HTTP loads, D5 and D7).

  | Param | Rule |
  |---|---|
  | `from`, `to` | ISO dates on `notice_date`, inclusive; `from` ≤ `to` |
  | `agency` | a uuid |
  | `type` | `offence_action_type`, at most 100 chars |
  | `q` | at most 200 chars, matched case-insensitively anywhere in `regulator_id`, `regulator_ref_number`, `notice_body` or `offence_breaches`; `%`, `_` and `\\` are literal |

  With none of them given, the default window applies: `notice_date` in the
  last 365 days (UTC), with no upper bound. So no request asks for everything;
  the cap (`NoticesController`) bounds the rest.
  """

  require Ash.Query

  alias EhsEnforcement.Enforcement.Notice

  @type filters :: %{
          from: Date.t() | nil,
          to: Date.t() | nil,
          agency: String.t() | nil,
          type: String.t() | nil,
          q: String.t() | nil
        }

  @doc "Validates the params; `{:error, message}` is a 400."
  @spec parse(map(), Date.t()) :: {:ok, filters()} | {:error, String.t()}
  def parse(params, today \\ Date.utc_today()) do
    with {:ok, from} <- date(params["from"], "from"),
         {:ok, to} <- date(params["to"], "to"),
         :ok <- ordered(from, to),
         {:ok, agency} <- uuid(params["agency"]),
         {:ok, type} <- text(params["type"], "type", 100),
         {:ok, q} <- text(params["q"], "q", 200) do
      {:ok, default_window(%{from: from, to: to, agency: agency, type: type, q: q}, today)}
    end
  end

  @doc "The notices read for `filters`, as `actor`."
  @spec query(filters(), term()) :: Ash.Query.t()
  def query(filters, actor) do
    Enum.reduce(
      [:from, :to, :agency, :type, :q],
      Ash.Query.for_read(Notice, :read, %{}, actor: actor),
      fn key, query -> filter_by(query, key, Map.fetch!(filters, key)) end
    )
  end

  defp default_window(%{from: nil, to: nil, agency: nil, type: nil, q: nil} = filters, today),
    do: %{filters | from: Date.add(today, -365)}

  defp default_window(filters, _today), do: filters

  defp filter_by(query, _key, nil), do: query
  defp filter_by(query, :from, from), do: Ash.Query.filter(query, notice_date >= ^from)
  defp filter_by(query, :to, to), do: Ash.Query.filter(query, notice_date <= ^to)
  defp filter_by(query, :agency, agency), do: Ash.Query.filter(query, agency_id == ^agency)
  defp filter_by(query, :type, type), do: Ash.Query.filter(query, offence_action_type == ^type)

  defp filter_by(query, :q, q) do
    pattern = "%" <> String.replace(q, ~r/([\\%_])/, "\\\\\\1") <> "%"

    Ash.Query.filter(
      query,
      ilike(regulator_id, ^pattern) or ilike(regulator_ref_number, ^pattern) or
        ilike(notice_body, ^pattern) or ilike(offence_breaches, ^pattern)
    )
  end

  defp date(value, name) do
    case blank(value) do
      nil ->
        {:ok, nil}

      text ->
        case Date.from_iso8601(text) do
          {:ok, date} -> {:ok, date}
          {:error, _} -> {:error, "#{name} must be a date (YYYY-MM-DD)"}
        end
    end
  end

  defp ordered(from, to) when is_nil(from) or is_nil(to), do: :ok

  defp ordered(from, to) do
    if Date.compare(from, to) == :gt, do: {:error, "from must not be after to"}, else: :ok
  end

  defp uuid(value) do
    case blank(value) do
      nil ->
        {:ok, nil}

      text ->
        case Ecto.UUID.cast(text) do
          {:ok, id} -> {:ok, id}
          :error -> {:error, "agency must be a uuid"}
        end
    end
  end

  defp text(value, name, max) do
    case blank(value) do
      nil -> {:ok, nil}
      text when byte_size(text) > max -> {:error, "#{name} is longer than #{max} characters"}
      text -> {:ok, text}
    end
  end

  defp blank(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      text -> text
    end
  end

  defp blank(_value), do: nil
end
