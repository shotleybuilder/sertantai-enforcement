defmodule EhsEnforcement.Grid.QueryTest do
  @moduledoc """
  `Grid.Query` beyond the kit's conformance cases: injection attempts, the
  page cap, the statement timeout and introspection.
  """
  use EhsEnforcement.DataCase, async: true

  # Both roles: the tenant search_path (public) as well as the admin one.
  @moduletag :tenant

  alias EhsEnforcement.Grid.{Error, Query}
  alias EhsEnforcement.GridConformance, as: GC
  alias EhsEnforcement.Repo

  setup do
    GC.load_fixture!()
    :ok
  end

  defp run(kind, descriptor, spec \\ GC.spec()), do: Query.run(spec, kind, GC.encode(descriptor))

  defp leaf(field, operator, value, extra \\ %{}),
    do: Map.merge(%{"field" => field, "operator" => operator, "value" => value}, extra)

  defp code(result) do
    assert {:error, %Error{code: code}} = result
    code
  end

  describe "injection" do
    test "identifiers outside the allowlist are unknown_column, wherever they appear" do
      bad = [~s(name"; DROP TABLE x; --), "name) OR (1=1", "salary::text", "*", "pg_sleep(1)"]

      for col <- bad do
        assert code(run("flat", %{"filters" => [leaf(col, "equals", "x")]})) == :unknown_column

        assert code(run("flat", %{"sorting" => [%{"column" => col, "direction" => "asc"}]})) ==
                 :unknown_column

        assert code(run("flat", %{"globalSearch" => "a", "searchColumns" => [col]})) ==
                 :unknown_column

        assert code(
                 run("flat", %{
                   "filters" => [leaf("name", "equals", nil, %{"valueColumn" => col})]
                 })
               ) == :unknown_column

        assert code(run("groupSummary", %{"grouping" => [%{"column" => col}]})) == :unknown_column

        assert code(run("groupDetail", %{"groupValues" => [%{"column" => col, "value" => 1}]})) ==
                 :unknown_column

        assert code(run("distinct", %{"column" => col})) == :unknown_column
        assert code(run("range", %{"column" => col})) == :unknown_column
      end
    end

    test "an aggregate alias must be a plain identifier" do
      grouping = [
        %{
          "column" => "dept",
          "aggregations" => [
            %{"function" => "sum", "column" => "salary", "alias" => ~s(x" FROM pg_user --)}
          ]
        }
      ]

      assert code(run("groupSummary", %{"grouping" => grouping})) == :unknown_column
    end

    test "an aggregate function outside the list is invalid_descriptor" do
      grouping = [
        %{
          "column" => "dept",
          "aggregations" => [%{"function" => "pg_sleep", "column" => "salary"}]
        }
      ]

      assert code(run("groupSummary", %{"grouping" => grouping})) == :invalid_descriptor
    end

    test "an interval offset must match the kit's pattern" do
      for offset <- ["1 day'; DROP TABLE x; --", "1 fortnight", "day"] do
        f =
          leaf("hired", "is_after", nil, %{"valueColumn" => "hired", "intervalOffset" => offset})

        assert code(run("flat", %{"filters" => [f]})) == :invalid_descriptor
      end

      f =
        leaf("hired", "is_after", nil, %{
          "valueColumn" => "hired",
          "intervalOffset" => " 6 months "
        })

      assert {:ok, %{rows: []}} = run("flat", %{"filters" => [f]})
    end

    test "values are bound, never spliced: quotes and SQL in a value match literally" do
      for v <- ["' OR '1'='1", "x'); DROP TABLE gridlite_conformance_employees; --", "\\"] do
        assert {:ok, %{rows: []}} = run("flat", %{"filters" => [leaf("name", "equals", v)]})
        assert {:ok, %{rows: []}} = run("flat", %{"filters" => [leaf("name", "contains", v)]})
        assert {:ok, %{rows: []}} = run("flat", %{"globalSearch" => v})
      end

      assert %{rows: [[8]]} = Repo.query!("SELECT COUNT(*) FROM gridlite_conformance_employees")
    end

    test "page fields must be safe integers" do
      for {page, size} <- [
            {"0; DROP", 2},
            {0, "2 OFFSET 0"},
            {0.5, 2},
            {0, 0},
            {9_007_199_254_740_991, 2}
          ] do
        assert code(run("flat", %{"page" => page, "pageSize" => size})) == :invalid_descriptor
      end
    end

    test "the type a value can't take is invalid_descriptor (SQLSTATE class 22)" do
      assert code(run("flat", %{"filters" => [leaf("hired", "equals", "not a date")]})) ==
               :invalid_descriptor

      assert code(run("flat", %{"filters" => [leaf("active", "in", ["maybe"])]})) ==
               :invalid_descriptor
    end
  end

  describe "the page cap" do
    setup do: %{spec: GC.spec(max_page_size: 3)}

    test "flat needs a page size within the cap", %{spec: spec} do
      assert code(run("flat", %{}, spec)) == :page_size_too_large
      assert code(run("flat", %{"page" => 0, "pageSize" => 4}, spec)) == :page_size_too_large
      assert {:ok, %{rows: rows}} = run("flat", %{"page" => 0, "pageSize" => 3}, spec)
      assert length(rows) == 3
    end

    test "a page size with no page is the first page, never the whole table", %{spec: spec} do
      assert {:ok, %{rows: rows}} = run("flat", %{"pageSize" => 2}, spec)
      assert length(rows) == 2
    end

    test "a group summary with no page size is the first groups, marked truncated", %{spec: spec} do
      assert {:ok, %{rows: rows, truncated: true}} =
               run("groupSummary", %{"grouping" => [%{"column" => "dept"}]}, spec)

      assert length(rows) == 3

      assert code(
               run(
                 "groupSummary",
                 %{"grouping" => [%{"column" => "dept"}], "page" => 0, "pageSize" => 4},
                 spec
               )
             ) == :page_size_too_large
    end

    test "a group's detail stops at the cap, marked truncated", %{spec: spec} do
      assert {:ok, %{rows: rows, truncated: true}} =
               run(
                 "groupDetail",
                 %{"groupValues" => [%{"column" => "active", "value" => true}]},
                 spec
               )

      assert length(rows) == 3
    end
  end

  test "introspect lists the served columns, their types and the cap" do
    assert {:ok, body} = Query.run(GC.spec(max_page_size: 50), "introspect", nil)
    assert body.allowedColumns == ~w(code id name dept salary bonus active hired meta)
    assert body.maxPageSize == 50

    assert Enum.map(body.columns, &{&1.name, &1.dataType}) == [
             {"code", "text"},
             {"id", "number"},
             {"name", "text"},
             {"dept", "text"},
             {"salary", "number"},
             {"bonus", "number"},
             {"active", "boolean"},
             {"hired", "date"},
             {"meta", "json"}
           ]
  end

  test "only the spec's columns are read and sent" do
    spec = GC.spec(columns: ~w(id name))

    assert {:ok, %{rows: [row | _], fields: fields}} =
             run("flat", %{"sorting" => [%{"column" => "id"}]}, spec)

    assert Enum.map(row.values, &elem(&1, 0)) == ["id", "name"]
    assert Enum.map(fields, & &1.name) == ["id", "name"]

    assert code(run("flat", %{"filters" => [leaf("salary", "equals", "1")]}, spec)) ==
             :unknown_column
  end
end
