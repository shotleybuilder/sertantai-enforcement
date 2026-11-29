defmodule EhsEnforcement.Repo.Migrations.DropLegacyTables do
  @moduledoc """
  Drops the eight legacy tables of the retired sync code (no resource, no code
  reference; admin-production-split.md §4.3, step 3b).

  Each pass drops its own schema's copy. The migration refuses to run while any
  of them holds a row, so it can't throw data away where it was never checked
  (it was 0 rows in dev on 2026-11-29; prod runs this at step 8).
  """
  use Ecto.Migration

  # Children before parents, from their foreign keys.
  @tables ~w(
    ehs_sync_logs ehs_sync_batches ehs_sync_sessions
    sync_progress sync_logs sync_sessions
    case_processing_logs simple_sync_sessions
  )

  def up do
    non_empty =
      Enum.filter(@tables, fn table -> table_exists?(table) and has_rows?(table) end)

    if non_empty != [] do
      raise "refusing to drop legacy tables that hold rows: #{Enum.join(non_empty, ", ")}"
    end

    for table <- @tables do
      execute("DROP TABLE IF EXISTS #{table}")
    end
  end

  defp table_exists?(table) do
    %{rows: [[exists?]]} =
      repo().query!("SELECT to_regclass($1) IS NOT NULL", [table], log: false)

    exists?
  end

  defp has_rows?(table) do
    %{rows: [[rows?]]} =
      repo().query!("SELECT EXISTS (SELECT 1 FROM #{table} LIMIT 1)", [], log: false)

    rows?
  end

  def down do
    raise Ecto.MigrationError, "dropping the legacy tables can't be undone; restore a backup"
  end
end
