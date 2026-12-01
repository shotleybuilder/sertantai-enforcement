defmodule EhsEnforcement.Legislation.TypeCodeTest do
  use ExUnit.Case, async: true

  alias EhsEnforcement.Legislation.TypeCode

  describe "type_code/1" do
    test "nil gives an empty code, not the atom lookup's error" do
      assert TypeCode.type_code(nil) == {:ok, [""]}
    end

    test "an unknown atom is an error" do
      assert {:error, _} = TypeCode.type_code(:not_a_type)
    end

    test "a string is wrapped in a list" do
      assert TypeCode.type_code("ukpga") == {:ok, ["ukpga"]}
    end
  end
end
