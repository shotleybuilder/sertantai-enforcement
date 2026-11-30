defmodule EhsEnforcement.Enforcement.Releases.Checks.Counts do
  @moduledoc """
  New, changed and deleted rows per table. Deleting more than 5% of a
  published table blocks; more than 1% warns.
  """
  @behaviour EhsEnforcement.Enforcement.Releases.Checks

  alias EhsEnforcement.Enforcement.Releases.{Draft, Published}

  @warn_share 0.01
  @block_share 0.05

  @impl true
  def name, do: "counts"

  @impl true
  def run(%{by_table: by_table, published: published, actor: actor}) do
    per_table =
      Map.new(by_table, fn {table, %{upsert: upserts, delete: deletes}} ->
        live = Map.fetch!(published, table)
        {changed, new} = Enum.split_with(upserts, &Map.has_key?(live, &1.row_id))
        deleted = Enum.count(deletes, &Map.has_key?(live, &1.row_id))

        total =
          if deleted > 0, do: Published.count(Draft.resource!(table), actor), else: 0

        share = if total > 0, do: deleted / total, else: 0.0

        {table,
         %{
           "new" => length(new),
           "changed" => length(changed),
           "deleted" => deleted,
           "deleted_unpublished" => length(deletes) - deleted,
           "published_total" => total,
           "delete_share" => Float.round(share, 4),
           "result" => Atom.to_string(level(share))
         }}
      end)

    level =
      per_table |> Map.values() |> Enum.map(&String.to_existing_atom(&1["result"])) |> worst()

    {level, per_table}
  end

  defp level(share) when share > @block_share, do: :block
  defp level(share) when share > @warn_share, do: :warn
  defp level(_share), do: :pass

  defp worst(levels), do: EhsEnforcement.Enforcement.Releases.Checks.worst(levels)
end
