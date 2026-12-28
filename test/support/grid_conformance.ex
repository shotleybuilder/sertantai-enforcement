defmodule EhsEnforcement.GridConformance do
  @moduledoc """
  svelte-gridlite-kit's HTTP conformance cases, vendored in
  `test/fixtures/gridlite_conformance/` (see its `SOURCE`), and the kit's
  normalisation (`packages/http-conformance/src/run.ts`), so a result can be
  compared with `expected.json`.
  """

  alias EhsEnforcement.Grid.Spec
  alias EhsEnforcement.Repo
  alias Jason.OrderedObject

  @dir Path.expand("../fixtures/gridlite_conformance", __DIR__)
  @external_resource Path.join(@dir, "cases.json")
  @external_resource Path.join(@dir, "expected.json")
  @external_resource Path.join(@dir, "fixture.sql")

  @cases @dir |> Path.join("cases.json") |> File.read!() |> Jason.decode!()
  @expected @dir
            |> Path.join("expected.json")
            |> File.read!()
            |> Jason.decode!()
            |> Map.fetch!("cases")
  @fixture @dir |> Path.join("fixture.sql") |> File.read!()

  def cases, do: @cases
  def expected(name), do: Map.fetch!(@expected, name)

  @doc "The conformance table as a grid: every column, the kit's C ordering."
  def spec(overrides \\ []) do
    struct!(
      %Spec{
        name: "conformance",
        table: "gridlite_conformance_employees",
        columns: ~w(code id name dept salary bonus active hired meta),
        collation: "C",
        data_version: "fixture-v1"
      },
      overrides
    )
  end

  @doc "Creates and fills the table (inside the test's sandbox transaction)."
  def load_fixture! do
    @fixture
    |> String.split(~r/;\s*\n/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.each(&Repo.query!/1)
  end

  @doc "`d` for a descriptor: JSON, base64url without padding."
  def encode(descriptor), do: descriptor |> Jason.encode!() |> Base.url_encode64(padding: false)

  @doc "The case's kind and descriptor."
  def request(%{"kind" => kind} = c) when kind in ["distinct", "range"],
    do: {kind, %{"column" => c["column"]}}

  def request(%{"kind" => kind, "q" => q}), do: {kind, q}

  @doc """
  A protocol response (its JSON), normalised as run.ts normalises an
  adapter's result. Unsorted groups become a sorted set of JSON strings in
  the response's key order, as run.ts compares them.
  """
  def normalise(c, json) when is_binary(json) do
    if unsorted_groups?(c),
      do: json |> Jason.decode!(objects: :ordered_objects) |> group_strings(c),
      else: normalise(c, Jason.decode!(json))
  end

  def normalise(%{"kind" => "flat", "q" => q}, %{"rows" => rows}) do
    ids = Enum.map(rows, & &1["id"])

    %{
      "ids" => if(sorted?(q), do: ids, else: Enum.sort(ids)),
      "rows" => rows |> Enum.map(&row(&1, MapSet.new())) |> Enum.sort_by(& &1["id"])
    }
  end

  def normalise(%{"kind" => kind}, %{"count" => n}) when kind in ["count", "groupCount"], do: n

  def normalise(%{"kind" => "groupSummary", "q" => q}, %{"rows" => rows}) do
    group_cols = MapSet.new(q["grouping"], & &1["column"])
    Enum.map(rows, fn r -> row(r, MapSet.new(Map.keys(r)) |> MapSet.difference(group_cols)) end)
  end

  def normalise(%{"kind" => "groupDetail", "q" => q}, %{"rows" => rows}) do
    ids = Enum.map(rows, & &1["id"])
    if sorted?(q), do: ids, else: Enum.sort(ids)
  end

  def normalise(%{"kind" => "distinct"}, %{"values" => values}), do: values
  def normalise(%{"kind" => "range"}, nil), do: nil

  def normalise(%{"kind" => "range"}, %{"min" => min, "max" => max}),
    do: %{"min" => num(min), "max" => num(max)}

  @doc "The expected value, in the same form (unsorted groups come as JSON strings)."
  def expected_value(%{"kind" => "groupSummary"} = c, value) do
    if unsorted_groups?(c),
      do: {:set, Enum.sort(value)},
      else: Enum.map(value, &row(&1, MapSet.new(Map.keys(&1))))
  end

  def expected_value(%{"kind" => "flat"}, value),
    do: Map.update!(value, "rows", fn rows -> Enum.map(rows, &row(&1, MapSet.new())) end)

  def expected_value(%{"kind" => "range"}, %{"min" => min, "max" => max}),
    do: %{"min" => num(min), "max" => num(max)}

  def expected_value(_case, value), do: value

  defp sorted?(q), do: (q["sorting"] || []) != []

  defp unsorted_groups?(%{"kind" => "groupSummary", "q" => q}),
    do: not sorted?(q) and q["pageSize"] == nil

  defp unsorted_groups?(_case), do: false

  defp group_strings(body, %{"q" => q}) do
    rows = body["rows"]
    group_cols = MapSet.new(q["grouping"], & &1["column"])

    strings =
      Enum.map(rows, fn %OrderedObject{values: pairs} ->
        pairs
        |> Enum.map(fn {k, v} ->
          {k, if(MapSet.member?(group_cols, k), do: value(v), else: aggregate(v))}
        end)
        |> OrderedObject.new()
        |> Jason.encode!()
      end)

    {:set, Enum.sort(strings)}
  end

  defp row(r, aggregate_keys) do
    Map.new(r, fn {k, v} ->
      {k, if(MapSet.member?(aggregate_keys, k), do: aggregate(v), else: value(v))}
    end)
  end

  defp aggregate(v) when is_binary(v) do
    case Float.parse(String.trim(v)) do
      {n, ""} -> num(n)
      _ -> value(v)
    end
  end

  defp aggregate(v), do: value(v)

  defp value(v) when is_binary(v) do
    if Regex.match?(~r/^\d{4}-\d{2}-\d{2}T00:00:00(\.000)?Z$/, v),
      do: binary_part(v, 0, 10),
      else: v
  end

  defp value(v) when is_number(v), do: num(v)
  defp value(v), do: v

  # Rounded to 6 places; an integral number as an integer, so 1 == 1.0.
  defp num(v) when is_integer(v), do: v

  defp num(v) when is_float(v) do
    r = Float.round(v, 6)
    if r == Float.round(r), do: trunc(r), else: r
  end

  defp num(v), do: v
end
