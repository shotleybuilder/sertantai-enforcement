defmodule EhsEnforcement.Grid.Encode do
  @moduledoc """
  Values as the GridLite protocol sends them (svelte-gridlite-kit#70,
  "Values"):

  - NULL → `null`; booleans, text and JSON as themselves;
  - integers within ±2^53 and finite floats as JSON numbers; other integers,
    NaN and infinities as strings;
  - NUMERIC as a number when it is a safe integer or has at most 15
    significant digits, otherwise its decimal string;
  - DATE as `YYYY-MM-DD`; timestamps as ISO 8601, with an offset only for
    `timestamptz`;
  - arrays as JSON arrays of encoded values (as PGLite returns them).
  """

  alias Jason.OrderedObject

  @max_safe 9_007_199_254_740_991

  @spec value(term()) :: term()
  def value(nil), do: nil
  def value(v) when is_integer(v) and abs(v) <= @max_safe, do: v
  def value(v) when is_integer(v), do: Integer.to_string(v)
  def value(v) when is_float(v), do: v
  def value(v) when v in [:NaN, :inf, :"-inf"], do: v |> Atom.to_string() |> js_special()
  def value(%Decimal{} = d), do: decimal(d)
  def value(%Date{} = d), do: Date.to_iso8601(d)
  def value(%NaiveDateTime{} = t), do: NaiveDateTime.to_iso8601(t)
  def value(%DateTime{} = t), do: DateTime.to_iso8601(t)
  def value(%Time{} = t), do: Time.to_iso8601(t)
  def value(v) when is_list(v), do: Enum.map(v, &value/1)
  def value(v), do: v

  defp js_special("NaN"), do: "NaN"
  defp js_special("inf"), do: "Infinity"
  defp js_special("-inf"), do: "-Infinity"

  defp decimal(d) do
    cond do
      Decimal.inf?(d) or Decimal.nan?(d) ->
        Decimal.to_string(d)

      Decimal.integer?(d) ->
        i = Decimal.to_integer(d)
        if abs(i) <= @max_safe, do: i, else: Decimal.to_string(d, :normal)

      significant_digits(d) <= 15 ->
        Decimal.to_float(d)

      true ->
        Decimal.to_string(d, :normal)
    end
  end

  defp significant_digits(d) do
    d |> Decimal.normalize() |> Map.fetch!(:coef) |> Integer.to_string() |> byte_size()
  end

  @doc """
  Result rows as JSON objects of encoded values, keys in the query's column
  order (group columns, aggregates, then `_count`), as the kit's adapters
  send them. The kit's conformance runner compares unsorted groups as JSON
  strings, so key order shows.
  """
  @spec rows([String.t()], [[term()]]) :: [OrderedObject.t()]
  def rows(columns, rows) do
    Enum.map(rows, fn row ->
      columns
      |> Enum.zip(row)
      |> Enum.map(fn {k, v} -> {k, value(v)} end)
      |> OrderedObject.new()
    end)
  end
end
