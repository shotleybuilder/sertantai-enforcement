defmodule EhsEnforcement.Repo.Migrations.AddLegislationAggregates do
  @moduledoc """
  Adds denormalized aggregate columns to legislation.

  Originally generated on 2025-11-25 inside a nested `ehs-enforcement` repo that
  was removed the same day (5588e647), so the file never landed here even though
  dev databases applied it. Restored with `add_if_not_exists` so it is a no-op on
  databases that already have the columns but lack the schema_migrations row.
  """

  use Ecto.Migration

  def up do
    alter table(:legislation) do
      add_if_not_exists :total_offences, :bigint, null: false, default: 0
      add_if_not_exists :total_cases, :bigint, null: false, default: 0
      add_if_not_exists :total_notices, :bigint, null: false, default: 0
      add_if_not_exists :first_used_date, :date
      add_if_not_exists :last_used_date, :date
    end
  end

  def down do
    alter table(:legislation) do
      remove_if_exists :last_used_date, :date
      remove_if_exists :first_used_date, :date
      remove_if_exists :total_notices, :bigint
      remove_if_exists :total_cases, :bigint
      remove_if_exists :total_offences, :bigint
    end
  end
end
