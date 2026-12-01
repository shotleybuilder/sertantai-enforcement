defmodule EhsEnforcement.Configuration do
  @moduledoc """
  Domain for managing application configuration and settings.

  This domain handles:
  - Scraping configuration profiles
  - Feature flags and toggles
  - System-wide settings
  - Rate limiting configurations
  """

  use Ash.Domain,
    extensions: [AshJsonApi.Domain]

  # Authorisation by image role: config :ehs_enforcement, :ash_authorize
  # (config/config.exs; admin-production-split.md §4.6).
  authorization do
    authorize(Application.compile_env!(:ehs_enforcement, :ash_authorize))
  end

  resources do
    resource(EhsEnforcement.Configuration.ScrapingConfig)
  end

  json_api do
    prefix("/api/configuration")

    routes do
      base_route "/scraping_configs", EhsEnforcement.Configuration.ScrapingConfig do
        get(:read)
        index(:read)
        post(:create)
        patch(:update)
        delete(:destroy)
      end
    end
  end
end
