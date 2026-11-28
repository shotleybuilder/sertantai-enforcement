defmodule EhsEnforcementWeb.ErrorHTMLTest do
  use EhsEnforcementWeb.ConnCase, async: true

  # Safe in the tenant image (docs-dev/architecture/admin-production-split.md §4.1)
  @moduletag :tenant

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template

  test "renders 404.html" do
    assert render_to_string(EhsEnforcementWeb.ErrorHTML, "404", "html", []) == "Not Found"
  end

  test "renders 500.html" do
    assert render_to_string(EhsEnforcementWeb.ErrorHTML, "500", "html", []) ==
             "Internal Server Error"
  end
end
