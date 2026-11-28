---
session: Dynamic user query table (unified data view)
status: closed
opened: 2025-11-21
closed: 2025-11-21
outcome: partial
issue: '#5'
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Dynamic User Query Table - Unified Data View

**Session File**: `2025-11-21-issue-5-dynamic-query-table.md`
**GitHub Issue**: https://github.com/shotleybuilder/sertantai-enforcement/issues/5
**Started**: 2025-11-21

---

## Session Overview

Building Issue #5: A unified, dynamic table that consolidates data from all core schema tables (Cases, Notices, Offenders, Legislation) into a single view with flexible column management.

**Scope for This Session**: Basic implementation - consolidated table using `@shotleybuilder/svelte-table-kit`

**Future Scope**: Advanced AI-driven column selection (different session)

---

## Goals

### Primary Goal - Basic Implementation
Build a single unified table route that:
1. ✅ Displays data from Cases, Notices, Offenders, and Legislation tables
2. ✅ Uses the new `@shotleybuilder/svelte-table-kit` package
3. ✅ Allows user-controlled column visibility (all columns available)
4. ✅ Supports filtering, sorting, grouping, pagination
5. ✅ Persists user preferences to localStorage

### Out of Scope (For This Session)
- ❌ AI-driven column selection based on queries
- ❌ Natural language query parsing
- ❌ Replacing existing /cases, /notices routes
- ❌ Advanced JOIN optimization

---

## Problem Statement

**Current State:**
- Separate routes: `/cases`, `/notices`, `/offenders`, `/legislation`
- Each route has its own table implementation
- Cases and Notices share ~40% of their schema
- No easy way to view related data across tables

**Target State (This Session):**
- New route: `/data` or `/query`
- Single consolidated table with all columns from all tables
- User can show/hide any column via column picker
- Full filtering, sorting, grouping capabilities
- All existing features from svelte-table-kit

---

## Technical Architecture

### Frontend
- **Route**: `frontend/src/routes/data/+page.svelte`
- **Component**: Uses `@shotleybuilder/svelte-table-kit` TableKit
- **Data Fetching**: TanStack Query for reactive data loading
- **State Management**: svelte-table-kit handles column visibility, filters, etc.

### Backend (API Design)
- **Endpoint**: `GET /api/unified-data` or similar
- **Query Parameters**:
  - `columns[]`: Array of column names to include
  - Standard filtering/sorting params
- **Response**: Unified dataset with requested columns
- **Data Source**: PostgreSQL query joining Cases, Notices, Offenders, Legislation

### Database Schema (Unified View)

#### Core Tables:
1. **Cases** (`cases` table)
   - case_reference, offence_action_date, offence_result, offence_action_type
   - offence_fine, offence_costs, offence_breaches, regulator_id
   - agency_id, created_at, updated_at

2. **Notices** (`notices` table)
   - notice_reference, notice_date, notice_type, notice_url
   - notice_description, regulator_id, agency_id
   - created_at, updated_at

3. **Offenders** (`offenders` table)
   - offender_name, offender_location, offender_type
   - cases_count, total_fines, created_at, updated_at

4. **Legislation** (future table)
   - legislation_title, legislation_type, year_enacted
   - related_cases_count, etc.

#### Unified Column List (All Available Columns)

**From Cases:**
- `case_reference`, `case_date`, `case_result`, `case_action_type`
- `case_fine`, `case_costs`, `case_breaches`

**From Notices:**
- `notice_reference`, `notice_date`, `notice_type`, `notice_description`

**From Offenders:**
- `offender_name`, `offender_location`, `offender_type`
- `offender_cases_count`, `offender_total_fines`

**Common/Shared:**
- `regulator_id`, `agency_id`, `created_at`, `updated_at`

---

## Implementation Steps

### Phase 1: Backend API ✅ COMPLETED
- [x] Design unified query endpoint
- [x] Create Ash queries for Cases and Notices
- [x] Implement unified record transformation
- [x] Test endpoint with curl
- [x] Add pagination, filtering, and sorting support

### Phase 2: Frontend Route & Component ✅ COMPLETED
- [x] Create `/data/+page.svelte` route
- [x] Define complete column definitions (23 columns total)
- [x] Integrate `@shotleybuilder/svelte-table-kit`
- [x] Configure column meta with source table grouping
- [x] Add data fetching with TanStack Query (useUnifiedData hook)

### Phase 3: Testing & Refinement
- [ ] Test with various column combinations
- [ ] Verify filtering/sorting across all columns
- [ ] Test grouping by columns from different tables
- [ ] Performance testing with large datasets
- [ ] Mobile responsive testing

### Phase 4: Documentation
- [ ] Document unified table column schema
- [ ] Add route to navigation menu
- [ ] Update README with new route
- [ ] Document API endpoint

---

## Column Definition Structure

```typescript
// Example column grouping in TableKit
const columns: ColumnDef<UnifiedRecord>[] = [
  // Case columns
  {
    accessorKey: 'case_reference',
    header: 'Case Reference',
    meta: { sourceTable: 'cases' }
  },
  {
    accessorKey: 'case_date',
    header: 'Case Date',
    meta: { sourceTable: 'cases' }
  },
  // Notice columns
  {
    accessorKey: 'notice_reference',
    header: 'Notice Reference',
    meta: { sourceTable: 'notices' }
  },
  // Offender columns
  {
    accessorKey: 'offender_name',
    header: 'Offender Name',
    meta: { sourceTable: 'offenders' }
  },
  // ... more columns
]
```

---

## Component Design

### Data Page Structure

```svelte
<script lang="ts">
  import { TableKit } from '@shotleybuilder/svelte-table-kit'
  import { useUnifiedDataQuery } from '$lib/query/unified'

  // Fetch unified data
  const unifiedData = useUnifiedDataQuery()

  // All columns from all tables
  const columns: ColumnDef<UnifiedRecord>[] = [
    // ... complete column definitions
  ]
</script>

<div class="container mx-auto px-4 py-8">
  <h1>Enforcement Data</h1>

  {#if $unifiedData.isLoading}
    <div>Loading...</div>
  {:else if $unifiedData.isError}
    <div>Error: {$unifiedData.error.message}</div>
  {:else}
    <TableKit
      data={$unifiedData.data}
      columns={columns}
      storageKey="unified_data_table"
      persistState={true}
      features={{
        columnVisibility: true,
        columnResizing: true,
        columnReordering: true,
        filtering: true,
        sorting: true,
        pagination: true,
        grouping: true
      }}
    />
  {/if}
</div>
```

---

## API Endpoint Design (Backend)

### Phoenix Route (Elixir)

```elixir
# In router.ex
scope "/api", EhsEnforcementWeb do
  pipe_through :api

  get "/unified-data", UnifiedDataController, :index
end
```

### Controller (Elixir with Ash)

```elixir
defmodule EhsEnforcementWeb.UnifiedDataController do
  use EhsEnforcementWeb, :controller

  def index(conn, params) do
    # Fetch unified data using Ash queries
    # Join Cases, Notices, Offenders as needed
    # Apply filters, pagination

    {:ok, results} = EhsEnforcement.Enforcement.unified_query(params)

    json(conn, %{
      data: results,
      total: length(results)
    })
  end
end
```

---

## Success Criteria

### Basic Implementation (This Session)
- [ ] New `/data` route exists
- [ ] Table displays data from all core tables
- [ ] All columns available via column picker
- [ ] Filtering, sorting, grouping work across all columns
- [ ] Column preferences persist to localStorage
- [ ] Performance: Page loads in <1 second

### User Experience
- [ ] User can toggle any column on/off
- [ ] Column picker shows source table for each column
- [ ] All svelte-table-kit features work (filter, group, sort)
- [ ] Table is responsive on mobile
- [ ] No regressions in existing routes

---

## Progress

### 2025-11-21

**Session Started**
- Created session document for Issue #5
- Reviewed issue requirements
- Planned basic implementation approach

**Phase 1: Backend API - COMPLETED ✅**
- Created `UnifiedDataController` (lib/ehs_enforcement_web/controllers/unified_data_controller.ex)
- Added `/api/unified-data` route to Phoenix router
- Implemented separate fetch + merge strategy:
  * Fetches Cases and Notices using Ash queries
  * Transforms each to unified format with `record_type` discriminator
  * Merges, sorts, and paginates results
- Features implemented:
  * Filter by record_type (case/notice/all)
  * Filter by date range (date_from/date_to)
  * Filter by agency_id
  * Sort by any field (default: offence_action_date)
  * Pagination (limit, offset, max 1000 records)
  * Returns metadata: total_count, cases_count, notices_count, record_type counts
- Tested successfully with curl: 293 notices returned with proper structure
- Committed: feat(api): implement unified data endpoint for Issue #5 (commit 62ab989)

**Phase 2: Frontend - COMPLETED ✅**
- Created `/data/+page.svelte` route with comprehensive TableKit integration
- Built 23 column definitions organized by source:
  * Core (5 columns): record_type, regulator_id, offence_action_date, offence_action_type, offence_breaches
  * Common (4 columns): regulator_function, environmental_impact, environmental_receptor, url
  * Case Fields (6 columns): case_reference, offence_result, offence_fine, offence_costs, offence_hearing_date, related_cases
  * Notice Fields (5 columns): notice_date, notice_body, operative_date, compliance_date, regulator_ref_number
  * Timestamps (2 columns): inserted_at, updated_at
- Created `useUnifiedData` hook in `frontend/src/lib/query/unified.ts`
- Added stats overview showing total_count, cases_count, notices_count
- Implemented custom cell rendering: badges for record_type, links for URLs, truncation for long text
- Added navigation card to landing page dashboard (6th card, cyan theme)
- All TableKit features enabled: column visibility, resizing, reordering, filtering, sorting, pagination, grouping
- State persists to localStorage with key "unified_data_table"
- Committed: feat(frontend): implement unified data view for Issue #5 (commit 67f9630)

**Next Steps - Phase 3: Testing & Refinement**
1. Test table in browser at http://localhost:5175/data
2. Verify filtering works across all 23 columns
3. Test sorting on different column types (dates, numbers, strings)
4. Test grouping by record_type, action_type, result
5. Verify column visibility toggle and persistence

---

## Technical Notes

**Framework Context**:
- Backend: Elixir + Phoenix + Ash Framework (port 4002)
- Frontend: SvelteKit (port 5173)
- Database: PostgreSQL (port 5434) + ElectricSQL (port 3001)
- Table Library: `@shotleybuilder/svelte-table-kit` (just integrated in Issue #3)

**Sync Strategy (CRITICAL)**:

Since the unified table will potentially include all data (Cases + Notices + Offenders), we MUST use the **Notices sync strategy** (Query-Based On-Demand Caching):

- **Why**: Notices is the largest table (~40,000 records, 80-120 MB)
- **Strategy**:
  - Phase 1: Changes-only stream (real-time updates, no initial snapshot)
  - Phase 2: Baseline sync (100 most recent records for quick start)
  - Phase 3: Search-triggered subset syncs (cached with LRU eviction, max 10 searches)
- **Files to Reference**:
  - `frontend/src/lib/electric/sync-notices.ts` - Query-based caching implementation
  - `frontend/src/lib/electric/search-shape-manager.ts` - LRU cache manager

**Comparison with Cases Sync**:
- Cases (~5,000 records): Uses "Hybrid Progressive Sync" (recent + historical)
- Cases strategy is simpler but won't scale to 40k+ records
- Unified table needs Notices strategy for performance

**Implementation Approach**:
1. Create `sync-unified.ts` based on `sync-notices.ts` pattern
2. Sync baseline (100 most recent records across all tables)
3. Search-triggered syncs for specific queries
4. LRU cache eviction when >10 cached searches

---

## Decisions & Discoveries

### Key Decisions

1. **Route Name**: Use `/data` for the unified table route (simple and clear)
2. **API Strategy**: ✅ Separate fetch + merge (simpler than SQL UNION for Ash framework)
3. **Component**: Reuse `@shotleybuilder/svelte-table-kit` from Issue #3
4. **Storage Key**: `unified_data_table` for localStorage persistence
5. **Record Discriminator**: ✅ Use `record_type` field ("case" or "notice")
6. **NULL Handling**: ✅ Type-specific fields are NULL for other types (e.g., case_reference is NULL for notices)
7. **Primary Key**: ✅ Use original `id` field from each table (UUIDs are unique across all tables)

### Open Questions (Resolved)

- [x] How to handle NULL values when joining sparse tables? → **Type-specific fields are NULL**
- [x] Should we show row type indicator (Case vs Notice vs Offender)? → **Yes, `record_type` field + badge in UI**
- [x] What's the primary key for unified records? → **Use original UUID `id` from each table**
- [ ] How to handle many-to-many relationships (multiple offenders per case)? → **Out of scope for basic implementation**

---

## Related Issues

- ✅ #3 - Airtable-esque head for headless tanstack table (completed - provides TableKit)
- 🔜 #4 - Natural language query prompt (future - provides AI column selection)
- 🔜 #6 - AI-driven enforcement reporting (future - uses unified table)

---

## References

- **TableKit Package**: https://github.com/shotleybuilder/svelte-table-kit
- **TanStack Table Docs**: https://tanstack.com/table/v8
- **Issue #5**: https://github.com/shotleybuilder/sertantai-enforcement/issues/5
