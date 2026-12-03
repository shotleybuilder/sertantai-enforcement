defmodule EhsEnforcement.Scraping do
  @moduledoc """
  The Scraping domain for managing HSE scraping operations.
  """

  use Ash.Domain,
    extensions: [AshPhoenix]

  # Authorisation by image role: config :ehs_enforcement, :ash_authorize
  # (config/config.exs; admin-production-split.md §4.6).
  authorization do
    authorize(Application.compile_env!(:ehs_enforcement, :ash_authorize))
  end

  resources do
    resource(EhsEnforcement.Scraping.ScrapeRequest)
    resource(EhsEnforcement.Scraping.ScrapeSession)
    resource(EhsEnforcement.Scraping.ProcessingLog)
    resource(EhsEnforcement.Scraping.ScrapedCase)
    resource(EhsEnforcement.Scraping.RawStoreCursor)
  end
end
