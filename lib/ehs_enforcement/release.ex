defmodule EhsEnforcement.Release do
  @moduledoc """
  Used for executing DB release tasks when run in production without Mix
  installed. `mix ehs.migrate` (and the `ecto.migrate` / `ash.migrate` aliases)
  call the same `migrate/0`.

  ## Two migration passes (docs-dev/architecture/admin-production-split.md §4.3)

  The repo keeps one migration set and runs it once per schema: `workbench` (the
  admin working copy), then `public` (the published copy). Each schema keeps its
  own `schema_migrations`. `prefix:` only reaches Ecto's DDL, so each pass also
  sets the connection's `search_path`: the migrations' `execute/1` SQL and the
  unqualified extension types (`citext`, `gin_trgm_ops`) resolve through it.
  """
  @app :ehs_enforcement

  @passes [{"workbench", "workbench, extensions"}, {"public", "public, extensions"}]
  @schemas ~w(workbench extensions app)

  @doc "The `{prefix, search_path}` of each migration pass, in run order."
  @spec passes() :: [{String.t(), String.t()}]
  def passes, do: @passes

  def migrate(opts \\ []) do
    _ = load_app()
    log = Keyword.get(opts, :log, true)

    for repo <- repos() do
      :ok = prepare_layout(repo)

      _ =
        for {prefix, search_path} <- @passes do
          {:ok, versions, _} =
            with_search_path(repo, search_path, fn ->
              Ecto.Migrator.with_repo(
                repo,
                &Ecto.Migrator.run(&1, :up, all: true, prefix: prefix)
              )
            end)

          if log, do: IO.puts("[#{prefix}] ran #{length(versions)} migration(s)")
        end
    end

    :ok
  end

  @doc """
  What to do with a database before the passes, given its layout:

    * `:fresh` - no `schema_migrations` anywhere: create the schemas, then migrate
    * `:moved` - `workbench` holds `schema_migrations`: migrate
    * `{:error, reason}` - `public` holds the app's migrations but there is no
      `workbench`: the schema move (`scripts/maintenance/schema-move/`) hasn't
      run. Migrating would build a second copy beside the live data, so refuse.
  """
  @spec layout_action(%{workbench_migrations?: boolean(), public_migrations?: boolean()}) ::
          :fresh | :moved | {:error, String.t()}
  def layout_action(%{workbench_migrations?: true}), do: :moved
  def layout_action(%{public_migrations?: false}), do: :fresh

  def layout_action(%{public_migrations?: true}) do
    {:error,
     "public.schema_migrations exists but workbench.schema_migrations doesn't: " <>
       "this database has the old single-schema layout. Run the schema move " <>
       "(scripts/maintenance/schema-move/) before migrating."}
  end

  defp prepare_layout(repo) do
    {:ok, result, _} =
      Ecto.Migrator.with_repo(repo, fn repo ->
        layout = %{
          workbench_migrations?: table_exists?(repo, "workbench"),
          public_migrations?: table_exists?(repo, "public")
        }

        case layout_action(layout) do
          :fresh ->
            for schema <- @schemas do
              _ = Ecto.Adapters.SQL.query!(repo, ~s(CREATE SCHEMA IF NOT EXISTS "#{schema}"), [])
            end

            :ok

          :moved ->
            :ok

          {:error, reason} ->
            {:error, reason}
        end
      end)

    case result do
      :ok -> :ok
      {:error, reason} -> raise reason
    end
  end

  defp table_exists?(repo, schema) do
    %{rows: [[exists?]]} =
      Ecto.Adapters.SQL.query!(repo, "SELECT to_regclass($1) IS NOT NULL", [
        "#{schema}.schema_migrations"
      ])

    exists?
  end

  # Starts the repo with the given search_path on every connection, for one pass.
  defp with_search_path(repo, search_path, fun) do
    config = Application.get_env(@app, repo, [])
    after_connect = {Postgrex, :query!, ["SET search_path TO #{search_path}", []]}
    Application.put_env(@app, repo, Keyword.put(config, :after_connect, after_connect))

    try do
      fun.()
    after
      Application.put_env(@app, repo, config)
    end
  end

  defp search_path_for(prefix) do
    {^prefix, search_path} = List.keyfind(@passes, prefix, 0)
    search_path
  end

  def migrate_ash do
    _ = load_app()

    _ = IO.puts("Running Ash migrations...")

    # In a release environment, Ash migrations should have already been
    # generated and converted to standard Ecto migrations.
    # The migrate() function above will handle both Ecto and Ash-generated migrations.

    # However, we can still run specific Ash data layer operations if needed
    try do
      # Ensure all Ash domains and resources are loaded
      domains = [
        EhsEnforcement.Accounts,
        EhsEnforcement.Configuration,
        EhsEnforcement.Enforcement,
        EhsEnforcement.Events,
        EhsEnforcement.Scraping
      ]

      # Load and verify all domains
      for domain <- domains do
        try do
          # Just ensure the domain is loaded - migrations should be handled by Ecto
          {:module, _} = Code.ensure_loaded(domain)
          _ = IO.puts("✓ Loaded Ash domain: #{inspect(domain)}")
        rescue
          error ->
            _ = IO.puts("⚠ Could not load Ash domain #{inspect(domain)}: #{inspect(error)}")
        end
      end

      _ = IO.puts("✓ Ash domains loaded successfully")
      _ = IO.puts("Note: Ash resource migrations are handled through standard Ecto migrations")
    rescue
      error ->
        _ = IO.puts("Warning: Error during Ash domain loading: #{inspect(error)}")

        _ =
          IO.puts(
            "This may not affect the migration if Ecto migrations include Ash-generated migrations"
          )
    end

    :ok
  end

  @doc "Rolls one schema (`workbench` or `public`) back to `version`; run it for both."
  def rollback(repo, version, prefix) when prefix in ["workbench", "public"] do
    _ = load_app()

    {:ok, _, _} =
      with_search_path(repo, search_path_for(prefix), fn ->
        Ecto.Migrator.with_repo(
          repo,
          &Ecto.Migrator.run(&1, :down, to: version, prefix: prefix)
        )
      end)
  end

  def status do
    _ = load_app()

    _ = IO.puts("=== EHS Enforcement Release Status ===")
    _ = IO.puts("Application: #{@app}")
    _ = IO.puts("Environment: #{Mix.env()}")

    # Check database connectivity
    for repo <- repos() do
      case repo.__adapter__.status(repo) do
        :up -> _ = IO.puts("✓ Database #{inspect(repo)}: Connected")
        :down -> _ = IO.puts("✗ Database #{inspect(repo)}: Disconnected")
        status -> _ = IO.puts("? Database #{inspect(repo)}: #{inspect(status)}")
      end
    end

    # Check migration status
    _ = IO.puts("\n=== Migration Status ===")

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn repo ->
          try do
            for {prefix, _search_path} <- @passes do
              status =
                Ecto.Migrator.migrations(repo, Ecto.Migrator.migrations_path(repo),
                  prefix: prefix
                )

              _ = IO.puts("Repository: #{inspect(repo)} [#{prefix}]")

              for {migration_status, version, description} <- status do
                indicator = if migration_status == :up, do: "✓", else: "✗"
                _ = IO.puts("  #{indicator} #{version} #{description}")
              end
            end
          rescue
            error ->
              _ =
                IO.puts(
                  "✗ Could not get migration status for #{inspect(repo)}: #{inspect(error)}"
                )
          end
        end)
    end

    :ok
  end

  def eval(code_string) do
    _ = load_app()
    {result, _binding} = Code.eval_string(code_string)
    result
  end

  def setup do
    :ok = create()
    :ok = migrate()
    :ok = seed()
  end

  def create do
    _ = load_app()

    for repo <- repos() do
      case repo.__adapter__.storage_up(repo.config) do
        :ok ->
          _ = IO.puts("✓ Database created successfully for #{inspect(repo)}")

        {:error, :already_up} ->
          _ = IO.puts("✓ Database already exists for #{inspect(repo)}")

        {:error, term} ->
          _ = IO.puts("✗ Error creating database for #{inspect(repo)}: #{inspect(term)}")
          System.halt(1)
      end
    end

    :ok
  end

  def seed do
    _ = load_app()

    seed_file = Path.join([Application.app_dir(@app, "priv"), "repo", "seeds.exs"])

    if File.exists?(seed_file) do
      {_result, _binding} = Code.eval_file(seed_file)
      _ = IO.puts("Database seeded successfully")
    else
      _ = IO.puts("No seed file found, skipping...")
    end

    :ok
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    Application.load(@app)
  end
end
