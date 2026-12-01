[
  import_deps: [
    :oban,
    :ash,
    :ash_postgres,
    :ash_json_api,
    :ash_oban,
    :ash_events,
    :ash_archival,
    :ecto,
    :ecto_sql,
    :phoenix
  ],
  subdirectories: ["priv/*/migrations"],
  plugins: [Phoenix.LiveView.HTMLFormatter],
  inputs: ["*.{heex,ex,exs}", "{config,lib,test}/**/*.{heex,ex,exs}", "priv/*/seeds.exs"]
]
