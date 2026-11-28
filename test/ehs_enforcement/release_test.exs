defmodule EhsEnforcement.ReleaseTest do
  @moduledoc """
  The two-pass migration runner (docs-dev/architecture/admin-production-split.md
  §4.3): its guard against an unmoved database, and the layout the two passes
  build on the (fresh) test database. Safe in both images.
  """
  use EhsEnforcement.DataCase, async: true

  alias EhsEnforcement.Release
  alias EhsEnforcement.Repo

  @moduletag :tenant

  describe "layout_action/1" do
    test "a database with workbench migrations is migrated" do
      assert Release.layout_action(%{workbench_migrations?: true, public_migrations?: true}) ==
               :moved
    end

    test "an empty database gets the schemas, then is migrated" do
      assert Release.layout_action(%{workbench_migrations?: false, public_migrations?: false}) ==
               :fresh
    end

    test "the old single-schema layout is refused" do
      assert {:error, reason} =
               Release.layout_action(%{workbench_migrations?: false, public_migrations?: true})

      assert reason =~ "schema move"
    end
  end

  describe "passes/0" do
    test "workbench first, then public, each with extensions on its path" do
      assert Release.passes() == [
               {"workbench", "workbench, extensions"},
               {"public", "public, extensions"}
             ]
    end
  end

  describe "the migrations" do
    test "name no schema, so each pass builds its own" do
      # Codegen writes `prefix: "public"` into references; strip it from any new
      # migration, or the workbench pass points its foreign keys at public.
      literal =
        "priv/repo/migrations/*.exs"
        |> Path.wildcard()
        |> Enum.filter(&(File.read!(&1) =~ ~r/prefix: "/))

      assert literal == []
    end
  end

  describe "the layout built by the two passes" do
    test "each schema has its own schema_migrations, and they agree" do
      versions = fn schema ->
        Repo
        |> Ecto.Adapters.SQL.query!("SELECT version FROM #{schema}.schema_migrations ORDER BY 1")
        |> Map.fetch!(:rows)
      end

      assert versions.("workbench") != []
      assert versions.("workbench") == versions.("public")
    end

    test "the extensions live in the extensions schema" do
      %{rows: rows} =
        Ecto.Adapters.SQL.query!(
          Repo,
          """
          SELECT e.extname, n.nspname FROM pg_extension e
          JOIN pg_namespace n ON n.oid = e.extnamespace
          WHERE e.extname IN ('citext', 'pg_trgm', 'uuid-ossp', 'pg_stat_statements')
          ORDER BY 1
          """,
          []
        )

      assert rows == [
               ["citext", "extensions"],
               ["pg_stat_statements", "extensions"],
               ["pg_trgm", "extensions"],
               ["uuid-ossp", "extensions"]
             ]
    end

    test "Oban's tables and enum are built in both schemas" do
      %{rows: rows} =
        Ecto.Adapters.SQL.query!(
          Repo,
          """
          SELECT to_regclass('workbench.oban_jobs') IS NOT NULL,
                 to_regclass('public.oban_jobs') IS NOT NULL,
                 to_regtype('workbench.oban_job_state') IS NOT NULL
          """,
          []
        )

      assert rows == [[true, true, true]]
    end
  end
end
