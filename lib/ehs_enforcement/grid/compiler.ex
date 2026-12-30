defmodule EhsEnforcement.Grid.Compiler do
  @moduledoc """
  Compiles GridLite descriptors to parameterised SQL for one `Grid.Spec`: a
  port of svelte-gridlite-kit's `packages/core/src/lib/query/builder.ts`, so
  the server answers as the kit's PGLite adapter does (kit#70, checked by
  `Grid.ConformanceTest`). Ported from sertantai-compliance's `Grid.Compiler`
  (2026-12-28); keep the two in step.

  Safety, as in the kit:
  - identifiers come only from the spec's allowlist, and are quoted; anything
    else is `unknown_column`;
  - every value is a bound parameter; LIMIT and OFFSET are checked integers.

  **Values are bound as text and cast to the column's type in SQL**
  (`CAST($1::text AS integer)`). PGLite binds untyped, and Postgres parses the
  text for the column; Postgrex binds typed. Casting in SQL keeps PGLite's
  behaviour, including its errors: a value the type can't take is SQLSTATE
  class 22, which `Grid.Query` reports as `invalid_descriptor`.

  **Computed columns** (enforcement's addition, 2026-12-28): a spec may serve
  a fixed SQL expression as a column (`Spec.computed`). Wherever the kit
  quotes a column, the compiler writes the expression in brackets, so
  filters, sorting, grouping and search treat it as any column. The
  expression is the spec's, never the request's.

  **Totals** (enforcement's addition, 2026-12-28, session grid totals): the
  `totals` kind counts the rows a descriptor's `filters`, `filterLogic` and
  `globalSearch` select, as `count` does, and sums the spec's `totals`
  columns over them. The kit's protocol has no ungrouped aggregate
  (`groupSummary` needs a group). The summed columns are the spec's, never
  the request's.

  **Collation:** a spec may set one for ordering and comparing text columns
  (the conformance table uses `"C"`, PGLite's). Cases and notices use the
  database's.
  """

  alias EhsEnforcement.Grid.{Error, Schema, Spec}

  defmodule Context do
    @moduledoc false
    @enforce_keys [
      :from,
      :columns,
      :allowed,
      :by_name,
      :collation,
      :base_where,
      :cap,
      :computed,
      :totals,
      :searched
    ]
    defstruct @enforce_keys
    @type t :: %__MODULE__{}
  end

  @type compiled :: %{
          sql: String.t(),
          params: [String.t() | nil],
          result: :rows | :count | :totals | :values | :range | :none,
          fields: [%{name: String.t(), dataType: String.t()}],
          truncate_at: pos_integer() | nil
        }

  @aggregates ~w(count sum avg min max)
  @valid_identifier ~r/^[a-zA-Z_][a-zA-Z0-9_]*$/
  @valid_interval ~r/^\d+\s+(second|minute|hour|day|week|month|year)s?$/i
  @like_escape "ESCAPE '\\'"
  @max_safe 9_007_199_254_740_991
  @text_types ["text", "character varying", "character"]

  @doc "A compile context for a spec and its columns (`Grid.Schema.columns/1`)."
  @spec context(Spec.t(), [Schema.column()]) :: Context.t()
  def context(%Spec{} = spec, columns) do
    %Context{
      from: quote_identifier!(spec.table),
      columns: columns,
      allowed: Enum.map(columns, & &1.name),
      by_name: Map.new(columns, &{&1.name, &1}),
      collation: spec.collation,
      base_where: spec.base_where,
      computed: Map.new(spec.computed, fn {name, %{sql: sql}} -> {name, sql} end),
      cap: spec.max_page_size,
      totals: spec.totals,
      searched: Enum.map(columns, & &1.name) -- spec.unsearched
    }
  end

  @doc """
  Compiles a descriptor of `kind` (`flat`, `count`, `groupSummary`,
  `groupCount`, `groupDetail`, `distinct`, `range`, and enforcement's
  `totals`).
  """
  @spec compile(String.t(), map(), Context.t()) :: {:ok, compiled()} | {:error, Error.t()}
  def compile(kind, d, %Context{} = ctx) when is_map(d) do
    {:ok, build(kind, d, ctx)}
  rescue
    e in Error -> {:error, e}
  end

  # ── Kinds ──────────────────────────────────────────────────────────────────

  defp build("flat", d, ctx) do
    {page, page_size} = flat_page(d, ctx.cap)
    {where, params} = where_clause(d, ctx, [], [])
    order = order_by(list(d, "sorting"), ctx)
    pagination = if page_size, do: pagination(page, page_size), else: ""

    sql = join(["SELECT #{select_list(ctx)}", "FROM #{ctx.from}", where, order, pagination])
    %{sql: sql, params: params, result: :rows, fields: fields(ctx.columns), truncate_at: nil}
  end

  defp build("totals", d, ctx) do
    {where, params} = where_clause(d, ctx, [], [])

    sums =
      Enum.map(ctx.totals, fn name ->
        col = column!(name, ctx)

        unless col.data_type == "number",
          do: raise(ArgumentError, "grid totals: #{name} is not a number column")

        "COALESCE(SUM(#{quote_column(name, ctx)}), 0) AS #{quoted_name(name)}"
      end)

    select = Enum.join([~s|COUNT(*) AS "count"| | sums], ", ")
    sql = join(["SELECT #{select}", "FROM #{ctx.from}", where])
    %{sql: sql, params: params, result: :totals, fields: [], truncate_at: nil}
  end

  defp build("count", d, ctx) do
    {where, params} = where_clause(d, ctx, [], [])
    sql = join([~s|SELECT COUNT(*) AS "total"|, "FROM #{ctx.from}", where])
    %{sql: sql, params: params, result: :count, fields: [], truncate_at: nil}
  end

  defp build("groupSummary", d, ctx) do
    grouping = grouping!(d)
    check_page_size(d["pageSize"], ctx.cap, false)
    {select, group_by, aggs} = group_by(grouping, ctx)
    {where, params} = where_clause(d, ctx, [], [])
    {having, params} = having(list(d, "aggregateFilters"), ctx, params)
    group_cols = Enum.map(grouping, & &1["column"])
    aliases = Enum.map(aggs, & &1.alias)

    order =
      case list(d, "sorting") do
        [] -> "ORDER BY " <> Enum.map_join(group_cols, ", ", &ordered(&1, ctx))
        sorting -> group_order_by(sorting, group_cols, aliases, ctx)
      end

    {pagination, truncate_at} =
      cond do
        ctx.cap && d["pageSize"] == nil ->
          {pagination(0, ctx.cap + 1), ctx.cap}

        Map.has_key?(d, "page") and Map.has_key?(d, "pageSize") ->
          {pagination(d["page"], d["pageSize"]), nil}

        true ->
          {"", nil}
      end

    sql =
      join(["SELECT #{select}", "FROM #{ctx.from}", where, group_by, having, order, pagination])

    fields =
      Enum.map(group_cols, &field(ctx.by_name[&1])) ++
        Enum.map(aggs, &%{name: &1.alias, dataType: &1.data_type}) ++
        [%{name: "_count", dataType: "number"}]

    %{sql: sql, params: params, result: :rows, fields: fields, truncate_at: truncate_at}
  end

  defp build("groupCount", d, ctx) do
    grouping = grouping!(d)
    cols = Enum.map_join(grouping, ", ", &quote_column(&1["column"], ctx))
    {where, params} = where_clause(d, ctx, [], [])
    {having, params} = having(list(d, "aggregateFilters"), ctx, params)

    sql =
      join([
        ~s|SELECT COUNT(*) AS "total" FROM (SELECT 1 FROM #{ctx.from}|,
        where,
        "GROUP BY #{cols}",
        having,
        ~s|) AS "_groups"|
      ])

    %{sql: sql, params: params, result: :count, fields: [], truncate_at: nil}
  end

  defp build("groupDetail", d, ctx) do
    group_values =
      case d["groupValues"] do
        [_ | _] = values -> values
        [] -> invalid!("groupDetail requires at least one group value")
        _ -> invalid!("`groupValues` must be an array")
      end

    {constraints, params} =
      Enum.reduce(group_values, {[], []}, fn gv, {parts, params} ->
        gv = if is_map(gv), do: gv, else: invalid!("a group value must be an object")
        col = column!(gv["column"], ctx)
        q = quote_column(col.name, ctx)

        case gv["value"] do
          nil ->
            {parts ++ ["#{q} IS NULL"], params}

          value ->
            {ph, params} = bind(params, text(value))
            {parts ++ ["#{q} = #{cast(ph, col)}"], params}
        end
      end)

    {where, params} = where_clause(d, ctx, constraints, params)
    order = order_by(list(d, "sorting"), ctx)
    limit = if ctx.cap, do: "LIMIT #{ctx.cap + 1}", else: ""

    sql = join(["SELECT #{select_list(ctx)}", "FROM #{ctx.from}", where, order, limit])
    %{sql: sql, params: params, result: :rows, fields: fields(ctx.columns), truncate_at: ctx.cap}
  end

  defp build("distinct", d, ctx) do
    col = column!(required_column!(d), ctx)
    q = quote_column(col.name, ctx)
    collate = collate_clause(ctx)

    {expr, condition} =
      if col.data_type == "json" do
        {"jsonb_object_keys(#{q}::jsonb)", "jsonb_typeof(#{q}::jsonb) = 'object'"}
      else
        {"#{q}::text", "#{q} IS NOT NULL"}
      end

    where = Enum.reject([ctx.base_where && "(#{ctx.base_where})", condition], &is_nil/1)

    sql =
      "SELECT DISTINCT (#{expr})#{collate} AS val FROM #{ctx.from} WHERE #{Enum.join(where, " AND ")} ORDER BY val LIMIT 200"

    %{sql: sql, params: [], result: :values, fields: [], truncate_at: nil}
  end

  defp build("range", d, ctx) do
    col = column!(required_column!(d), ctx)

    if col.data_type == "number" do
      q = quote_column(col.name, ctx)
      where = if ctx.base_where, do: "WHERE (#{ctx.base_where})", else: ""

      sql =
        join([
          "SELECT MIN(#{q})::numeric AS min_val, MAX(#{q})::numeric AS max_val",
          "FROM #{ctx.from}",
          where
        ])

      %{sql: sql, params: [], result: :range, fields: [], truncate_at: nil}
    else
      %{sql: "", params: [], result: :none, fields: [], truncate_at: nil}
    end
  end

  defp build(kind, _d, _ctx), do: invalid!("unknown kind #{inspect(kind)}")

  # ── Paging ─────────────────────────────────────────────────────────────────

  # A capped server needs a page size, and pages from 0 when none is given.
  defp flat_page(d, nil) do
    if Map.has_key?(d, "page") and Map.has_key?(d, "pageSize"),
      do: {d["page"], d["pageSize"]},
      else: {nil, nil}
  end

  defp flat_page(d, cap) do
    check_page_size(d["pageSize"], cap, true)
    {Map.get(d, "page", 0), d["pageSize"]}
  end

  defp check_page_size(nil, cap, true),
    do:
      raise(
        Error.new(:page_size_too_large, "flat needs a pageSize of at most #{cap} on this server")
      )

  defp check_page_size(size, cap, _required)
       when is_number(cap) and is_number(size) and size > cap,
       do:
         raise(
           Error.new(:page_size_too_large, "pageSize #{size} is over this server's cap of #{cap}")
         )

  defp check_page_size(_size, _cap, _required), do: :ok

  defp pagination(page, page_size) do
    size = safe_integer(page_size)
    page = safe_integer(page)

    cond do
      size == nil or size <= 0 ->
        invalid!("pageSize must be positive and a safe integer, got #{Jason.encode!(page_size)}")

      page == nil or page < 0 ->
        invalid!("page must be non-negative and a safe integer, got #{Jason.encode!(page)}")

      page * size > @max_safe ->
        invalid!("page * pageSize exceeds the safe integer range")

      true ->
        "LIMIT #{size} OFFSET #{page * size}"
    end
  end

  defp safe_integer(n) when is_integer(n) and abs(n) <= @max_safe, do: n

  defp safe_integer(n) when is_float(n) and abs(n) <= @max_safe do
    if n == Float.round(n), do: trunc(n), else: nil
  end

  defp safe_integer(_), do: nil

  # ── WHERE ──────────────────────────────────────────────────────────────────

  # The base WHERE, the filter tree, global search, then `extra` (group values).
  defp where_clause(d, ctx, extra, params) do
    filters =
      case Map.get(d, "filters") do
        nil -> []
        list when is_list(list) -> list
        _ -> invalid!("`filters` must be an array")
      end

    logic = logic(d["filterLogic"])
    {filter_sql, count, params} = node_list(filters, logic, ctx, params)

    filter_part =
      cond do
        filter_sql == "" -> nil
        logic == " OR " and count > 1 -> "(#{filter_sql})"
        true -> filter_sql
      end

    {search_part, params} = search(d, ctx, params)

    parts =
      Enum.reject(
        [ctx.base_where && "(#{ctx.base_where})", filter_part, search_part | extra],
        &is_nil/1
      )

    {if(parts == [], do: "", else: "WHERE " <> Enum.join(parts, " AND ")), params}
  end

  defp logic("or"), do: " OR "
  defp logic(_), do: " AND "

  defp node_list(nodes, joiner, ctx, params) do
    {parts, params} =
      Enum.reduce(nodes, {[], params}, fn node, {parts, params} ->
        case filter_node(node, ctx, params) do
          {nil, params} -> {parts, params}
          {sql, params} -> {parts ++ [sql], params}
        end
      end)

    {Enum.join(parts, joiner), length(parts), params}
  end

  defp filter_node(%{"children" => children} = node, ctx, params) when is_list(children) do
    case node_list(children, logic(node["logic"]), ctx, params) do
      {"", _, params} -> {nil, params}
      {sql, _, params} -> {"(#{sql})", params}
    end
  end

  defp filter_node(%{} = leaf, ctx, params) do
    if valid_leaf?(leaf), do: condition(leaf, ctx, params), else: {nil, params}
  end

  defp filter_node(_other, _ctx, _params), do: invalid!("a filter must be an object")

  defp valid_leaf?(leaf) do
    truthy?(leaf["field"]) and
      (leaf["operator"] in ["is_empty", "is_not_empty"] or truthy?(leaf["valueColumn"]) or
         leaf["value"] not in [nil, ""])
  end

  defp truthy?(v), do: v not in [nil, false, "", 0]

  defp condition(%{"field" => field, "operator" => op} = leaf, ctx, params) do
    col = column!(field, ctx)
    q = quote_column(col.name, ctx)

    if truthy?(leaf["valueColumn"]) do
      {column_comparison(col, op, leaf, ctx), params}
    else
      value_condition(op, col, q, leaf["value"], ctx, params)
    end
  end

  defp condition(leaf, ctx, params),
    do: condition(Map.put_new(leaf, "operator", nil), ctx, params)

  defp column_comparison(col, op, leaf, ctx) do
    rhs_col = column!(leaf["valueColumn"], ctx)
    rhs = quote_column(rhs_col.name, ctx)

    rhs =
      case leaf["intervalOffset"] do
        offset when offset in [nil, ""] ->
          rhs

        offset when is_binary(offset) ->
          trimmed = String.trim(offset)

          if Regex.match?(@valid_interval, trimmed),
            do: "#{rhs} + INTERVAL '#{trimmed}'",
            else: invalid!("Invalid interval: #{Jason.encode!(offset)}")

        offset ->
          invalid!("Invalid interval: #{Jason.encode!(offset)}")
      end

    lhs = ordered(col.name, ctx)

    case op do
      "equals" -> "#{lhs} = #{rhs}"
      "not_equals" -> "#{lhs} IS DISTINCT FROM #{rhs}"
      op when op in ["greater_than", "is_after"] -> "#{lhs} > #{rhs}"
      op when op in ["less_than", "is_before"] -> "#{lhs} < #{rhs}"
      "greater_or_equal" -> "#{lhs} >= #{rhs}"
      "less_or_equal" -> "#{lhs} <= #{rhs}"
      op -> invalid!(~s(Operator "#{op}" does not support column-to-column comparison))
    end
  end

  @comparisons %{
    "greater_than" => ">",
    "less_than" => "<",
    "greater_or_equal" => ">=",
    "less_or_equal" => "<=",
    "is_before" => "<",
    "is_after" => ">"
  }

  defp value_condition("equals", col, q, value, _ctx, params) do
    {ph, params} = bind(params, text(value))
    {"#{q} = #{cast(ph, col)}", params}
  end

  defp value_condition("not_equals", col, q, value, _ctx, params) do
    {ph, params} = bind(params, text(value))
    {"#{q} IS DISTINCT FROM #{cast(ph, col)}", params}
  end

  defp value_condition("contains", _col, q, value, _ctx, params) do
    {ph, params} = bind(params, escape_like(value))
    {"#{q} ILIKE '%' || #{ph}::text || '%' #{@like_escape}", params}
  end

  defp value_condition("not_contains", _col, q, value, _ctx, params) do
    {ph, params} = bind(params, escape_like(value))
    {"(#{q} IS NULL OR #{q} NOT ILIKE '%' || #{ph}::text || '%' #{@like_escape})", params}
  end

  defp value_condition("starts_with", _col, q, value, _ctx, params) do
    {ph, params} = bind(params, escape_like(value))
    {"#{q} ILIKE #{ph}::text || '%' #{@like_escape}", params}
  end

  defp value_condition("ends_with", _col, q, value, _ctx, params) do
    {ph, params} = bind(params, escape_like(value))
    {"#{q} ILIKE '%' || #{ph}::text #{@like_escape}", params}
  end

  defp value_condition("is_empty", _col, q, _value, _ctx, params),
    do: {"(#{q} IS NULL OR #{q}::text = '')", params}

  defp value_condition("is_not_empty", _col, q, _value, _ctx, params),
    do: {"(#{q} IS NOT NULL AND #{q}::text != '')", params}

  defp value_condition(op, col, _q, value, ctx, params) when is_map_key(@comparisons, op) do
    {ph, params} = bind(params, text(value))
    {"#{ordered(col.name, ctx)} #{@comparisons[op]} #{cast(ph, col)}", params}
  end

  defp value_condition("in", col, q, values, _ctx, params) do
    case values do
      [_ | _] ->
        {phs, params} =
          Enum.reduce(values, {[], params}, fn v, {phs, params} ->
            {ph, params} = bind(params, text(v))
            {phs ++ [cast(ph, col)], params}
          end)

        {"#{q} IN (#{Enum.join(phs, ", ")})", params}

      _ ->
        {"FALSE", params}
    end
  end

  defp value_condition("jsonb_has_key", _col, q, value, _ctx, params) do
    {ph, params} = bind(params, text(value))
    {"#{q} ? #{ph}::text", params}
  end

  defp value_condition("jsonb_not_has_key", _col, q, value, _ctx, params) do
    {ph, params} = bind(params, text(value))
    {"(#{q} IS NULL OR NOT (#{q} ? #{ph}::text))", params}
  end

  defp value_condition(op, _col, _q, _value, _ctx, _params),
    do: raise(Error.new(:unknown_operator, "Unknown filter operator: #{op}"))

  defp search(d, ctx, params) do
    term = d["globalSearch"]

    columns =
      case Map.get(d, "searchColumns") do
        nil -> ctx.searched
        cols when is_list(cols) -> cols
        _ -> invalid!("`searchColumns` must be an array")
      end

    if truthy?(term) and columns != [] do
      {ph, params} = bind(params, escape_like(term))

      parts =
        Enum.map(columns, fn name ->
          "#{quote_column(column!(name, ctx).name, ctx)}::text ILIKE '%' || #{ph}::text || '%' #{@like_escape}"
        end)

      {"(" <> Enum.join(parts, " OR ") <> ")", params}
    else
      {nil, params}
    end
  end

  # ── ORDER BY ───────────────────────────────────────────────────────────────

  defp order_by([], _ctx), do: ""

  defp order_by(sorting, ctx) do
    "ORDER BY " <>
      Enum.map_join(sorting, ", ", fn s ->
        s = sort!(s)
        "#{ordered(column!(s["column"], ctx).name, ctx)} #{direction(s)}"
      end)
  end

  defp group_order_by(sorting, group_cols, aliases, ctx) do
    valid = MapSet.new(group_cols ++ ["_count" | aliases])

    {parts, sorted} =
      sorting
      |> Enum.map(&sort!/1)
      |> Enum.filter(&MapSet.member?(valid, &1["column"]))
      |> Enum.map_reduce(MapSet.new(), fn s, sorted ->
        col = s["column"]

        cond do
          col == "_count" ->
            {"COUNT(*) #{direction(s)}", sorted}

          col in aliases and col not in group_cols ->
            {"#{quote_identifier!(col)} #{direction(s)}", sorted}

          true ->
            {"#{ordered(col, ctx)} #{direction(s)}", MapSet.put(sorted, col)}
        end
      end)

    tiebreak = for g <- group_cols, not MapSet.member?(sorted, g), do: "#{ordered(g, ctx)} ASC"
    "ORDER BY " <> Enum.join(parts ++ tiebreak, ", ")
  end

  defp sort!(%{} = s), do: s
  defp sort!(_), do: invalid!("a sort must be an object")

  defp direction(%{"direction" => "desc"}), do: "DESC"
  defp direction(_), do: "ASC"

  # ── GROUP BY and HAVING ────────────────────────────────────────────────────

  defp grouping!(d) do
    case d["grouping"] do
      [_ | _] = grouping -> Enum.map(grouping, &group!/1)
      [] -> invalid!("grouping requires at least one group")
      _ -> invalid!("`grouping` must be an array")
    end
  end

  defp group!(%{} = g), do: g
  defp group!(_), do: invalid!("a group must be an object")

  defp group_by(grouping, ctx) do
    cols = Enum.map(grouping, &column!(&1["column"], ctx))

    {aggs, _seen} =
      grouping
      |> Enum.flat_map(fn g -> list(g, "aggregations") end)
      |> Enum.reduce({[], %{"_count" => "COUNT(*)"}}, fn agg, {aggs, seen} ->
        agg = if is_map(agg), do: agg, else: invalid!("an aggregation must be an object")
        fun = aggregate_function!(agg["function"])
        {expr, data_type} = aggregate_expr(fun, agg["column"], ctx)
        alias_name = aggregation_alias(agg, fun)

        case Map.fetch(seen, alias_name) do
          {:ok, ^expr} when alias_name != "_count" ->
            {aggs, seen}

          {:ok, _} ->
            invalid!("Duplicate aggregate alias: #{Jason.encode!(alias_name)}")

          :error ->
            entry = %{
              alias: alias_name,
              sql: "#{expr} AS #{quote_identifier!(alias_name)}",
              data_type: data_type
            }

            {aggs ++ [entry], Map.put(seen, alias_name, expr)}
        end
      end)

    select =
      Enum.map(cols, &select_column(&1, ctx)) ++
        Enum.map(aggs, & &1.sql) ++ [~s|COUNT(*) AS "_count"|]

    group_by = "GROUP BY " <> Enum.map_join(cols, ", ", &quote_column(&1.name, ctx))
    {Enum.join(select, ", "), group_by, aggs}
  end

  defp aggregate_function!(fun) when fun in @aggregates, do: fun
  defp aggregate_function!(fun), do: invalid!("Invalid aggregate function: #{inspect(fun)}")

  defp count_all?("count", column), do: column in [nil, "", "*"]
  defp count_all?(_fun, _column), do: false

  defp aggregate_expr(fun, column, ctx) do
    if count_all?(fun, column) do
      {"COUNT(*)", "number"}
    else
      col = column!(column, ctx)
      type = if fun in ["min", "max"], do: col.data_type, else: "number"
      {"#{String.upcase(fun)}(#{quote_column(col.name, ctx)})", type}
    end
  end

  defp aggregation_alias(agg, fun) do
    cond do
      truthy?(agg["alias"]) -> to_string(agg["alias"])
      count_all?(fun, agg["column"]) -> "count_all"
      true -> "#{fun}_#{agg["column"]}"
    end
  end

  @having_ops %{
    "greater_than" => ">",
    "less_than" => "<",
    "greater_or_equal" => ">=",
    "less_or_equal" => "<=",
    "equals" => "=",
    "not_equals" => "!="
  }

  defp having(filters, ctx, params) do
    {parts, params} =
      Enum.reduce(filters, {[], params}, fn af, {parts, params} ->
        af = if is_map(af), do: af, else: invalid!("an aggregate filter must be an object")
        fun = aggregate_function!(af["function"])

        expr =
          cond do
            count_all?(fun, af["column"]) ->
              "COUNT(*)"

            truthy?(af["column"]) ->
              "#{String.upcase(fun)}(#{quote_column(column!(af["column"], ctx).name, ctx)})"

            true ->
              invalid!("Non-count aggregate filters require a column")
          end

        case number_text(af["value"]) do
          nil ->
            {parts, params}

          value ->
            op =
              Map.get(@having_ops, af["operator"]) ||
                raise Error.new(
                        :unknown_operator,
                        "Unknown aggregate filter operator: #{af["operator"]}"
                      )

            {ph, params} = bind(params, value)
            {parts ++ ["#{expr} #{op} CAST(#{ph}::text AS numeric)"], params}
        end
      end)

    {if(parts == [], do: "", else: "HAVING " <> Enum.join(parts, " AND ")), params}
  end

  # JS `Number(raw)`, finite, as text; nil when the filter is skipped.
  defp number_text(v) when is_integer(v), do: Integer.to_string(v)
  defp number_text(v) when is_float(v), do: text(v)

  defp number_text(v) when is_binary(v) do
    case String.trim(v) do
      "" ->
        nil

      s ->
        case Float.parse(s) do
          {_n, ""} -> s
          _ -> nil
        end
    end
  end

  defp number_text(_), do: nil

  # ── Columns and identifiers ────────────────────────────────────────────────

  defp required_column!(d) do
    case d["column"] do
      c when is_binary(c) -> c
      _ -> invalid!("`column` must be a string")
    end
  end

  defp column!(name, ctx) when is_binary(name) do
    case Map.fetch(ctx.by_name, name) do
      {:ok, col} ->
        col

      :error ->
        message =
          if Regex.match?(@valid_identifier, name),
            do: "Column not found: #{Jason.encode!(name)}",
            else: "Invalid column name: #{Jason.encode!(name)}"

        raise Error.new(:unknown_column, message)
    end
  end

  defp column!(name, _ctx),
    do: raise(Error.new(:unknown_column, "Invalid column name: #{inspect(name)}"))

  # An allowlisted name: quoted, with embedded quotes doubled.
  # A computed column is its spec's expression, in brackets.
  defp quote_column(name, ctx) do
    case Map.fetch(ctx.computed, name) do
      {:ok, sql} -> "(#{sql})"
      :error -> quoted_name(name)
    end
  end

  defp quoted_name(name), do: ~s("#{String.replace(name, ~s("), ~s(""))}")

  # A column for ordering or comparing, under the spec's collation if it has one.
  defp ordered(name, ctx) do
    col = column!(name, ctx)
    q = quote_column(name, ctx)
    if col.collatable and ctx.collation, do: q <> collate_clause(ctx), else: q
  end

  defp collate_clause(%{collation: nil}), do: ""
  defp collate_clause(%{collation: c}), do: ~s( COLLATE "#{String.replace(c, ~s("), "")}")

  # Names that don't come from the allowlist (the table, aggregate aliases).
  defp quote_identifier!(name) when is_binary(name) do
    if Regex.match?(@valid_identifier, name),
      do: ~s("#{name}"),
      else: raise(Error.new(:unknown_column, "Invalid column name: #{Jason.encode!(name)}"))
  end

  defp quote_identifier!(name),
    do: raise(Error.new(:unknown_column, "Invalid column name: #{inspect(name)}"))

  defp select_list(ctx), do: Enum.map_join(ctx.columns, ", ", &select_column(&1, ctx))

  # Types GridLite reads as text but Postgrex returns otherwise (uuid) go as
  # text. Arrays stay arrays: PGLite returns them as JSON arrays.
  defp select_column(col, ctx) do
    q = quote_column(col.name, ctx)

    cond do
      col.data_type == "text" and col.postgres_type not in ["ARRAY" | @text_types] ->
        "#{q}::text AS #{quoted_name(col.name)}"

      Map.has_key?(ctx.computed, col.name) ->
        "#{q} AS #{quoted_name(col.name)}"

      true ->
        q
    end
  end

  defp fields(columns), do: Enum.map(columns, &field/1)
  defp field(col), do: %{name: col.name, dataType: col.data_type}

  # ── Values ─────────────────────────────────────────────────────────────────

  defp bind(params, value) do
    params = params ++ [value]
    {"$#{length(params)}", params}
  end

  # The cast type comes from the catalog (`format_type`), not from the request.
  defp cast(ph, col), do: "CAST(#{ph}::text AS #{col.cast_type})"

  # A value as PGLite sends it: text, as JavaScript's String() would write it.
  @doc false
  @spec text(nil | boolean() | String.t() | number() | map() | list()) :: String.t() | nil
  def text(nil), do: nil
  def text(v) when is_binary(v), do: v
  def text(true), do: "true"
  def text(false), do: "false"
  def text(v) when is_integer(v), do: Integer.to_string(v)

  def text(v) when is_float(v) do
    if v == Float.round(v) and abs(v) < 1.0e21,
      do: v |> trunc() |> Integer.to_string(),
      else: Float.to_string(v)
  end

  def text(v) when is_map(v) or is_list(v), do: Jason.encode!(v)

  # Escape LIKE metacharacters so the value matches literally (with ESCAPE '\').
  defp escape_like(value), do: Regex.replace(~r/[\\%_]/, text(value) || "", "\\\\\\0")

  defp list(d, key) do
    case Map.get(d, key) do
      nil -> []
      l when is_list(l) -> l
      _ -> invalid!("`#{key}` must be an array")
    end
  end

  defp join(parts), do: parts |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(" ")

  @spec invalid!(String.t()) :: no_return()
  defp invalid!(message), do: raise(Error.new(:invalid_descriptor, message))
end
