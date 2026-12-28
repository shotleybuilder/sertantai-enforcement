defmodule EhsEnforcement.Grid.QueryTimeoutTest do
  @moduledoc "The statement timeout. Synchronous: it changes the app's config."
  use EhsEnforcement.DataCase, async: false

  # Both roles: the tenant search_path (public) as well as the admin one.
  @moduletag :tenant

  alias EhsEnforcement.Grid.Query
  alias EhsEnforcement.GridConformance, as: GC
  alias EhsEnforcement.Repo

  setup do
    GC.load_fixture!()
    :ok
  end

  defp run(kind, descriptor, spec), do: Query.run(spec, kind, GC.encode(descriptor))

  test "a query over the statement timeout fails, with nothing sent back" do
    Repo.query!(
      "CREATE VIEW grid_slow AS SELECT e.*, pg_sleep(0.2)::text AS z FROM gridlite_conformance_employees e"
    )

    spec = GC.spec(table: "grid_slow", columns: ~w(id name))
    previous = Application.get_env(:ehs_enforcement, Query)
    Application.put_env(:ehs_enforcement, Query, statement_timeout_ms: 50)
    on_exit(fn -> Application.put_env(:ehs_enforcement, Query, previous || []) end)

    assert_raise RuntimeError, ~r/query_canceled|statement timeout/, fn ->
      run("count", %{}, spec)
    end
  end
end
