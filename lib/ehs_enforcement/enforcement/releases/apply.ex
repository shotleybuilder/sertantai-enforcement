defmodule EhsEnforcement.Enforcement.Releases.Apply do
  @moduledoc """
  Writes rows into `public` for Publish and Rollback: upserts of frozen rows
  through each resource's `:publish` action (parents first), real deletes
  through `:purge` (children first), and the published metrics recompute.

  Every function here must run inside `Published.with_published/1`, in the
  caller's transaction. A failure raises, so the caller's transaction rolls
  back.
  """

  require Ash.Query

  alias EhsEnforcement.Enforcement.Metrics
  alias EhsEnforcement.Enforcement.Releases.Draft

  @batch_size 500

  @doc "Upserts frozen rows, `%{table => [row]}`, parents first."
  @spec upsert!(%{String.t() => [map()]}, term()) :: :ok
  def upsert!(rows_by_table, actor) do
    for {table, resource} <- Draft.resources(),
        rows = Map.get(rows_by_table, table, []),
        rows != [] do
      result =
        rows
        |> Enum.map(&%{row: &1})
        |> Ash.bulk_create(resource, :publish,
          actor: actor,
          batch_size: @batch_size,
          notify?: false,
          return_errors?: true,
          stop_on_error?: true
        )

      unless result.status == :success do
        raise "publish of #{table} failed: #{inspect(result.errors)}"
      end
    end

    :ok
  end

  @doc "Really deletes rows, `%{table => [id]}`, children first."
  @spec purge!(%{String.t() => [Ecto.UUID.t()]}, term()) :: :ok
  def purge!(ids_by_table, actor) do
    for {table, resource} <- Enum.reverse(Draft.resources()),
        ids = Map.get(ids_by_table, table, []),
        ids != [],
        chunk <- Enum.chunk_every(ids, 5_000) do
      result =
        resource
        |> Ash.Query.filter(id in ^chunk)
        |> Ash.bulk_destroy(:purge, %{},
          actor: actor,
          strategy: [:stream],
          notify?: false,
          return_errors?: true,
          stop_on_error?: true
        )

      unless result.status == :success do
        raise "purge of #{table} failed: #{inspect(result.errors)}"
      end
    end

    :ok
  end

  @doc "Rebuilds the published metrics from the published data (§4.4, Metrics)."
  @spec refresh_metrics!() :: :ok
  def refresh_metrics! do
    {:ok, _metrics} = Metrics.refresh_all_metrics(:automation)
    :ok
  end
end
