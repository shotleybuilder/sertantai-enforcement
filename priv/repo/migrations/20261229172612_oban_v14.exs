defmodule EhsEnforcement.Repo.Migrations.ObanV14 do
  use Ecto.Migration

  # Oban 2.21+ (migration v14) adds 'suspended' to oban_job_state and counts
  # it among the unique-job states. As in AddOban, pass the prefix of the
  # current pass: workbench, then public (admin-production-split.md §4.3).
  def up, do: Oban.Migration.up(version: 14, prefix: prefix() || "public")

  def down, do: Oban.Migration.down(version: 14, prefix: prefix() || "public")
end
