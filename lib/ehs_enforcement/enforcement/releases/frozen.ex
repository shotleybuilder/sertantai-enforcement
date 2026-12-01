defmodule EhsEnforcement.Enforcement.Releases.Frozen do
  @moduledoc """
  Frozen copies of rows and their hashes (`admin-production-split.md` §4.4).

  A row is frozen as a JSON map of its attributes (string keys, the values as
  `Jason` encodes them). The hash is sha256 over a canonical encoding with
  sorted keys, so it is the same for the map as built and as read back from
  JSONB.
  """

  @doc "The frozen JSON copy of a record: every attribute of its resource."
  @spec freeze(Ash.Resource.Record.t()) :: map()
  def freeze(%resource{} = record) do
    resource
    |> Ash.Resource.Info.attributes()
    |> Map.new(fn %{name: name} -> {name, Map.get(record, name)} end)
    |> Jason.encode!()
    |> Jason.decode!()
  end

  @doc "The sha256 (lower-case hex) of a frozen row."
  @spec hash(map()) :: String.t()
  def hash(row) when is_map(row), do: sha256(Jason.encode!(canonical(row)))

  @doc "The release-level hash: sha256 over item hashes, in (source_table, row_id) order."
  @spec items_hash([%{source_table: String.t(), row_id: String.t(), sha256: String.t()}]) ::
          String.t()
  def items_hash(items) do
    items
    |> Enum.sort_by(&{&1.source_table, &1.row_id})
    |> Enum.map_join("\n", &"#{&1.source_table}:#{&1.row_id}:#{&1.sha256}")
    |> sha256()
  end

  defp canonical(map) when is_map(map) do
    map
    |> Enum.map(fn {k, v} -> {to_string(k), canonical(v)} end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Jason.OrderedObject.new()
  end

  defp canonical(list) when is_list(list), do: Enum.map(list, &canonical/1)
  defp canonical(other), do: other

  defp sha256(data), do: :crypto.hash(:sha256, data) |> Base.encode16(case: :lower)
end
