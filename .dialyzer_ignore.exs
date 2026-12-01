# Evaluated as Elixir: the list at the end is the filters.
base = [
  # This file contains patterns to ignore specific Dialyzer warnings.
  # Patterns can be:
  # - Regular expressions: ~r"pattern"
  # - Tuples: {"file_pattern", :warning_type, ~c"message_pattern"}
  #
  # Run `mix dialyzer --list-unused-filters` to see which filters are not being used.
  # Keep this file minimal - only add filters for known false positives.

  # Role returns a compile-time constant (ENFORCEMENT_ROLE). Dialyzer only sees
  # the admin build, so the :tenant half of each spec and the tenant? compare
  # look impossible. They're real in the tenant image.
  {"lib/ehs_enforcement/role.ex", :extra_range},
  {"lib/ehs_enforcement/role.ex", :exact_compare},

  # Additional call errors - function contract mismatches in legacy code
  {"lib/ehs_enforcement/scraping/ea/notice_processor.ex", :call},

  # AI client module type - Dialyzer prefers specific union over general module() type
  {"lib/ehs_enforcement/ai/client.ex", :contract_supertype},

  # AgencyBehavior module attribute - false positive on @behaviour directive
  {"lib/ehs_enforcement/scraping/agencies/hse.ex", :pattern_match},

  # HSE case scraper retry logic - pattern match on rate limit error
  {"lib/ehs_enforcement/scraping/hse/case_scraper.ex", :pattern_match},

  # Unused helper functions - may be used in future or kept for reference
  {"lib/ehs_enforcement/scraping/ea/notice_processor.ex", :unused_fun},

  # EA notice processor - unknown type from external Ash.Expr
  {"lib/ehs_enforcement/scraping/ea/notice_processor.ex", :unknown_type},
  {"lib/ehs_enforcement/scraping/ea/notice_processor.ex", :guard_fail},

  # Utility module - unknown types from complex map structures
  {"lib/ehs_enforcement/utility.ex", :unknown_type},

  # LookupTable - Dialyzer doesn't see that lookup/1 can return :not_found
  {"lib/ehs_enforcement/legislation/lookup_table.ex", :pattern_match},
  {"lib/ehs_enforcement/legislation/lookup_table.ex", :contract_supertype},

  # TieredMatcher - Dialyzer pattern match false positive on enriched data
  {"lib/ehs_enforcement/legislation/tiered_matcher.ex", :pattern_match}
]

# AshDiagram is a dev-only dependency (not in the PLT): its calls in the
# diagrams task are unknown in dev. In test (CI) the task isn't compiled, so the
# filter would be unused, and an unused filter fails the run.
if Mix.env() == :dev do
  [{"lib/mix/tasks/diagrams.generate.ex", :unknown_function} | base]
else
  base
end
