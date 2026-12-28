defmodule EhsEnforcement.Grid.Schema do
  @moduledoc """
  The served columns of a `Grid.Spec`, read from the catalog: their GridLite
  `dataType` (as core's `mapPostgresType`), their Postgres type, and the type
  the compiler casts bound values to.
  """

  alias EhsEnforcement.Grid.Spec
  alias EhsEnforcement.Repo

  @type column :: %{
          name: String.t(),
          data_type: String.t(),
          postgres_type: String.t(),
          cast_type: String.t(),
          collatable: boolean(),
          nullable: boolean(),
          has_default: boolean()
        }

  @sql """
  SELECT a.attname, c.data_type, format_type(a.atttypid, a.atttypmod),
         t.typcollation <> 0, NOT a.attnotnull, a.atthasdef
  FROM pg_attribute a
  JOIN pg_type t ON t.oid = a.atttypid
  JOIN information_schema.columns c
    ON c.table_schema = current_schema() AND c.table_name = $1 AND c.column_name = a.attname
  WHERE a.attrelid = to_regclass($1) AND a.attnum > 0 AND NOT a.attisdropped
  ORDER BY a.attnum
  """

  @doc """
  The spec's columns, in the spec's order, its computed columns included
  (typed by the spec, nullable). Raises if one is missing.
  """
  @spec columns(Spec.t()) :: [column()]
  def columns(%Spec{table: table, columns: wanted, computed: computed}) do
    %{rows: rows} = Repo.query!(@sql, [table])

    by_name =
      Map.new(rows, fn [name, data_type, cast_type, collatable, nullable, has_default] ->
        {name,
         %{
           name: name,
           data_type: grid_type(data_type),
           postgres_type: data_type,
           cast_type: cast_type,
           collatable: collatable,
           nullable: nullable,
           has_default: has_default
         }}
      end)

    by_name = Map.merge(by_name, Map.new(computed, fn {name, c} -> {name, computed(name, c)} end))

    Enum.map(wanted, fn name ->
      Map.get(by_name, name) || raise ArgumentError, "grid #{table}: no column #{name}"
    end)
  end

  defp computed(name, %{type: type}) do
    %{
      name: name,
      data_type: grid_type(type),
      postgres_type: type,
      cast_type: type,
      collatable: type in ["text", "character varying"],
      nullable: true,
      has_default: false
    }
  end

  @number ~w(integer bigint smallint numeric decimal real double\ precision serial bigserial smallserial money)
  @date [
    "date",
    "timestamp without time zone",
    "timestamp with time zone",
    "time without time zone",
    "time with time zone",
    "interval"
  ]

  @doc "GridLite's `dataType` for a Postgres type name (core's `mapPostgresType`)."
  @spec grid_type(String.t()) :: String.t()
  def grid_type(postgres_type) do
    t = String.downcase(postgres_type)

    cond do
      t in @number -> "number"
      t in @date -> "date"
      t == "boolean" -> "boolean"
      t in ["json", "jsonb"] -> "json"
      true -> "text"
    end
  end
end
