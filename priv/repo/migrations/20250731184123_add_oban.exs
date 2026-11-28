defmodule EhsEnforcement.Repo.Migrations.AddOban do
  use Ecto.Migration

  # Oban ignores both search_path and Ecto's migration prefix (it defaults to
  # "public"), so pass the prefix of the current pass explicitly: workbench gets
  # the live Oban tables, public an empty copy (admin-production-split.md §4.3).
  # The pass creates the schema itself, hence create_schema: false.
  def up, do: Oban.Migration.up(prefix: prefix() || "public", create_schema: false)

  def down, do: Oban.Migration.down(version: 1, prefix: prefix() || "public")
end
