defmodule EhsEnforcement.Enforcement.DeadBulkActionsTest do
  @moduledoc """
  `Case`/`Offence :bulk_create` ended with `add_error` on success, so every
  run returned an error, and `Case :scrape_ea_cases_historical` did the same.
  None had a caller; they're deleted (#27).
  """
  use ExUnit.Case, async: true

  alias EhsEnforcement.Enforcement.{Case, Offence}

  test "the success-as-error actions are gone" do
    refute Ash.Resource.Info.action(Case, :bulk_create)
    refute Ash.Resource.Info.action(Case, :scrape_ea_cases_historical)
    refute Ash.Resource.Info.action(Offence, :bulk_create)
  end

  test "no code interface still points at them" do
    # function_exported?/3 doesn't load a module, so a refute on an unloaded
    # one passes vacuously (#11). Load them, and check a live interface.
    Code.ensure_loaded!(EhsEnforcement.Enforcement)
    Code.ensure_loaded!(Case)
    assert function_exported?(EhsEnforcement.Enforcement, :create_agency, 2)

    refute function_exported?(EhsEnforcement.Enforcement, :bulk_create_cases, 1)
    refute function_exported?(EhsEnforcement.Enforcement, :bulk_create_offences, 1)
    refute function_exported?(Case, :bulk_create, 1)
    refute function_exported?(Case, :scrape_ea_cases_historical, 1)
  end
end
