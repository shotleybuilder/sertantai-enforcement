defmodule EhsEnforcement.Grid.ConformanceTest do
  @moduledoc """
  Every svelte-gridlite-kit HTTP conformance case (vendored), through
  `Grid.Query` over the kit's fixture table, compared with the results the
  kit's PGLite adapter gives (`expected.json`): the value, or the error code.
  """
  use EhsEnforcement.DataCase, async: true

  # Both roles: the tenant search_path (public) as well as the admin one.
  @moduletag :tenant

  alias EhsEnforcement.Grid.{Error, Query}
  alias EhsEnforcement.GridConformance, as: GC

  setup do
    GC.load_fixture!()
    :ok
  end

  for c <- GC.cases() do
    @case c
    test "#{c["kind"]}: #{c["name"]}" do
      c = @case
      {kind, descriptor} = GC.request(c)
      result = Query.run(GC.spec(), kind, GC.encode(descriptor))

      case GC.expected(c["name"]) do
        %{"ok" => true, "value" => value} ->
          assert {:ok, body} = result
          assert GC.normalise(c, Jason.encode!(body)) == GC.expected_value(c, value)

        %{"ok" => false, "code" => code} ->
          assert {:error, %Error{code: got}} = result
          assert Atom.to_string(got) == code
      end
    end
  end
end
