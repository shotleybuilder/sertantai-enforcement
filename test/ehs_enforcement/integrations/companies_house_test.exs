defmodule EhsEnforcement.Integrations.CompaniesHouseTest do
  use ExUnit.Case, async: true

  alias EhsEnforcement.Integrations.CompaniesHouse

  describe "search_companies/2" do
    # Both are refused before any HTTP call, so no stub is needed.
    test "refuses an empty name" do
      assert CompaniesHouse.search_companies("") == {:error, :invalid_company_name}
    end

    test "refuses nil" do
      assert CompaniesHouse.search_companies(nil) == {:error, :invalid_company_name}
    end
  end
end
