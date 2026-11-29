defmodule EhsEnforcement.Events do
  @moduledoc """
  Domain for event tracking and audit trail functionality.
  Handles automatic logging of enforcement data changes for compliance and debugging.
  """

  use Ash.Domain,
    validate_config_inclusion?: false

  # Authorisation by image role: config :ehs_enforcement, :ash_authorize
  # (config/config.exs; admin-production-split.md §4.6).
  authorization do
    authorize(Application.compile_env!(:ehs_enforcement, :ash_authorize))
  end

  resources do
    resource(EhsEnforcement.Events.Event)
  end
end
