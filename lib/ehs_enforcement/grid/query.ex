defmodule EhsEnforcement.Grid.Query do
  @moduledoc """
  Answers one GridLite protocol request for a `Grid.Spec`
  (svelte-gridlite-kit#70): decodes `d`, compiles it, runs it under a
  statement timeout and encodes the body.

  Returns `{:ok, body}` or `{:error, %Grid.Error{}}` for a rejected query
  (400). Anything else raises, and the controller answers 500 `internal`.

  **Raw SQL, not Ash** (CLAUDE.md's grid exception): the compiler takes
  identifiers only from the spec's allowlist, binds every value, checks LIMIT
  and OFFSET, and always applies `base_where`; each query runs under a
  statement timeout. Who may call it is the controller's check, since no Ash
  policy runs here. Ported from sertantai-compliance (2026-12-28).

  `totals` is enforcement's own kind, not the protocol's: `{count, sums}`
  over the rows the descriptor selects (`Spec.totals`; session 2026-12-28,
  grid totals).
  """

  alias EhsEnforcement.Grid.{Compiler, Descriptor, Encode, Error, Schema, Spec}
  alias EhsEnforcement.Repo

  @kinds ~w(flat count groupSummary groupCount groupDetail distinct range totals introspect)

  @spec kind?(String.t()) :: boolean()
  def kind?(kind), do: kind in @kinds

  @spec run(Spec.t(), String.t(), String.t() | nil) :: {:ok, term()} | {:error, Error.t()}
  def run(%Spec{} = spec, "introspect", _d) do
    columns = Schema.columns(spec)

    {:ok,
     %{
       columns:
         Enum.map(columns, fn c ->
           %{
             name: c.name,
             dataType: c.data_type,
             postgresType: c.postgres_type,
             nullable: c.nullable,
             hasDefault: c.has_default
           }
         end),
       allowedColumns: Enum.map(columns, & &1.name),
       maxPageSize: spec.max_page_size
     }}
  end

  def run(%Spec{} = spec, kind, d) do
    with {:ok, descriptor} <- Descriptor.decode(d),
         ctx = Compiler.context(spec, Schema.columns(spec)),
         {:ok, compiled} <- Compiler.compile(kind, descriptor, ctx) do
      execute(compiled)
    end
  end

  defp execute(%{result: :none}), do: {:ok, nil}

  defp execute(%{result: :values} = c) do
    # As the kit's adapters: a distinct list that fails is empty.
    case query(c) do
      {:ok, %{rows: rows}} -> {:ok, %{values: Enum.map(rows, fn [v] -> v end)}}
      {:error, %Error{} = e} -> {:error, e}
      {:error, _} -> {:ok, %{values: []}}
    end
  end

  defp execute(c) do
    case query(c) do
      {:ok, result} -> {:ok, body(c, result)}
      {:error, %Error{} = e} -> {:error, e}
      {:error, reason} -> raise "grid query failed: #{inspect(reason)}"
    end
  end

  defp body(%{result: :count}, %{rows: [[n]]}), do: %{count: n}

  defp body(%{result: :totals}, %{columns: [_count | names], rows: [[n | sums]]}),
    do: %{count: n, sums: names |> Enum.zip(Enum.map(sums, &Encode.value/1)) |> Map.new()}

  defp body(%{result: :range}, %{rows: [[min, max]]}) do
    if is_nil(min) or is_nil(max),
      do: nil,
      else: %{min: Encode.value(min), max: Encode.value(max)}
  end

  defp body(%{result: :rows, fields: fields, truncate_at: cap}, %{columns: columns, rows: rows}) do
    rows = Encode.rows(columns, rows)

    if cap && length(rows) > cap,
      do: %{rows: Enum.take(rows, cap), fields: fields, truncated: true},
      else: %{rows: rows, fields: fields}
  end

  # One transaction per query, so `SET LOCAL statement_timeout` bounds it.
  # A value the column's type can't take (SQLSTATE class 22) is the caller's
  # error, as in the kit's adapters.
  defp query(%{sql: sql, params: params}) do
    timeout =
      Application.get_env(:ehs_enforcement, __MODULE__, [])[:statement_timeout_ms] || 5_000

    Repo.transaction(fn ->
      _ = Repo.query!("SET LOCAL statement_timeout = #{Integer.to_string(timeout)}")

      case Repo.query(sql, params) do
        {:ok, result} ->
          result

        {:error, %Postgrex.Error{postgres: %{pg_code: "22" <> _, message: message}}} ->
          Repo.rollback(Error.new(:invalid_descriptor, message))

        {:error, reason} ->
          Repo.rollback(reason)
      end
    end)
  end
end
