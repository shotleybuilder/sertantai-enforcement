defmodule EhsEnforcementWeb.ErrorJSONTest do
  use EhsEnforcementWeb.ConnCase, async: true

  # Safe in the tenant image (docs-dev/architecture/admin-production-split.md §4.1)
  @moduletag :tenant

  test "renders 404" do
    assert EhsEnforcementWeb.ErrorJSON.render("404.json", %{}) == %{
             errors: %{detail: "Not Found"}
           }
  end

  test "renders 500" do
    assert EhsEnforcementWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
