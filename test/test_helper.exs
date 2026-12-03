# Configure ExUnit for robust concurrent testing
# See: .claude/sessions/2025-10-19-Test-Environment.md
# Image role (docs-dev/architecture/admin-production-split.md §4.1). The admin build
# (the default) runs the whole suite except the tenant-only router test. The tenant
# build (ENFORCEMENT_ROLE=tenant) runs only tests tagged :tenant (safe in both images)
# or :tenant_only, since the rest exercise admin routes, scrapers and Oban.
role_filters =
  case EhsEnforcement.Role.role() do
    :tenant -> [exclude: [:test], include: [:tenant, :tenant_only]]
    :admin -> [exclude: [:integration, :slow, :external, :tenant_only, :memory]]
  end

ExUnit.start(
  # Limit concurrent test files to prevent resource exhaustion
  # With 8 CPU cores, default would be 16, but DB-heavy tests need more connections each
  # Temporarily reduced to 2 for Phase 2C verification (from 4)
  # Background: Each test case uses multiple DB connections (main process + Sandbox.allow for async operations)
  # This prevents "connection not available" errors and connection pool exhaustion
  # Increase back to 4 once auth-related test failures are fully resolved
  max_cases: 2,

  # Increase timeout for heavy operations (metrics refresh, complex queries)
  # 2 minutes - necessary for dashboard metric calculations and large data operations
  timeout: 120_000,

  # Exclude slow, integration, and external tests by default for faster development cycles
  # Note: :heavy tests (like dashboard) are INCLUDED by default with limited max_cases
  # Run with: mix test --include slow --include integration --include external
  # Or exclude heavy: mix test --exclude heavy
  # :external tests make live HTTP calls to agency websites (ORR, FRA, MCA)
  exclude: Keyword.fetch!(role_filters, :exclude),
  include: Keyword.get(role_filters, :include, [])
)

# Configure Ecto SQL Sandbox for test isolation
# Each test runs in a transaction that's rolled back after completion
# This ensures tests don't interfere with each other's data
Ecto.Adapters.SQL.Sandbox.mode(EhsEnforcement.Repo, :manual)
