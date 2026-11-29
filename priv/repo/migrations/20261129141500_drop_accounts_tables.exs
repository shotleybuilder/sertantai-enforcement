defmodule EhsEnforcement.Repo.Migrations.DropAccountsTables do
  @moduledoc """
  Step 4b, migration 2 of 2: drops the retired local login's tables
  (admin-production-split.md §4.6; session 2026-11-29-admin-split-retire-login).

  Unlike `DropLegacyTables` there is no refuse-if-rows guard: the rows are
  login records, and since `RetireUserFks` nothing references them. Each pass
  drops its own schema's copy, children first. Irreversible: restore the
  pre-4b dump to go back.
  """
  use Ecto.Migration

  @tables ~w(user_identities tokens users)

  def up do
    for table <- @tables do
      execute("DROP TABLE IF EXISTS #{table}")
    end
  end

  def down do
    raise Ecto.MigrationError,
      message: "DropAccountsTables is irreversible: restore the pre-4b dump to go back"
  end
end
