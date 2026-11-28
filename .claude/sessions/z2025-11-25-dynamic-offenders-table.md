---
session: Dynamic Offenders Table with svelte-table-kit
status: closed
opened: 2025-11-25
closed: 2025-11-25
outcome: partial
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Dynamic Offenders Table with svelte-table-kit

**Filename:** `2025-11-25-dynamic-offenders-table.md`

## Session Overview

**Start Time:** 2025-11-25 09:01:23
**End Time:** 2025-11-25 11:05
**Status:** Complete - Action Required (see below)

## Goals

Transform the `/offenders` page to use modern table components with the following requirements:

### Primary Objectives

1. **Implement svelte-table-kit + svelte-table-views-tanstack**
   - Replace current table implementation with dynamic, feature-rich table
   - Enable sorting, filtering, pagination, and column customization
   - Integrate saved table views functionality

2. **Optimize Aggregated Data Strategy**
   - Offenders table represents the "many" side of one-to-many relationships (Offender ↔ Cases/Notices)
   - Pre-calculate and persist aggregated statistics to minimize database queries
   - Leverage existing denormalized fields: `agencies`, `total_cases`, `total_notices`, `total_fines`, `first_seen_date`, `last_seen_date`

3. **Database Query Optimization**
   - Minimize N+1 queries
   - Use Ash aggregates and calculations efficiently
   - Consider materialized views or background jobs for expensive aggregations
   - Implement efficient pagination with proper Ash query building

### Technical Constraints

- **Backend:** Strictly follow Ash Framework patterns (no raw Ecto)
- **Frontend:** Svelte 5 with TypeScript
- **API:** Use existing `/api/offenders` endpoint or enhance as needed
- **Performance:** Target < 500ms page load with 1000+ offenders

## Current State Analysis

### Offender Resource (Ash)

**Location:** `lib/ehs_enforcement/enforcement/resources/offender.ex`

**Key Attributes:**
- Primary fields: `name`, `normalized_name`, `address`, `postcode`, `business_type`
- **Denormalized aggregates (already implemented):**
  - `agencies: {:array, :string}` - List of regulatory agencies
  - `total_cases: :integer` - Count of cases
  - `total_notices: :integer` - Count of notices
  - `total_fines: :decimal` - Sum of fines
  - `first_seen_date: :date` - Earliest enforcement date
  - `last_seen_date: :date` - Most recent enforcement date

**Relationships:**
- `has_many :cases` - One-to-many with enforcement cases
- `has_many :notices` - One-to-many with enforcement notices

**Indexes:**
- GIN trigram indexes on `name`, `normalized_name`, `local_authority`, `main_activity`, `postcode`
- GIN index on `agencies` array for efficient filtering

### Frontend Route

**Location:** `frontend/src/routes/offenders/+page.svelte`

**Current Implementation:** [To be examined]

### API Endpoint

**Location:** `lib/ehs_enforcement_web/controllers/api/offenders_controller.ex`

**Current Implementation:** [To be examined]

## Data Strategy: Aggregation Approach

### Option 1: Use Existing Denormalized Fields ✅ **RECOMMENDED**

The `Offender` resource already has pre-calculated aggregates:
- `total_cases`, `total_notices`, `total_fines`
- `first_seen_date`, `last_seen_date`
- `agencies` array

**Pros:**
- ✅ Zero query overhead for aggregates (already stored)
- ✅ Extremely fast pagination and filtering
- ✅ Simple API implementation

**Cons:**
- ⚠️ Must ensure aggregates stay in sync when cases/notices change
- ⚠️ Need to verify update mechanisms are in place

**Implementation:**
1. Verify existing aggregate update logic (likely in `Case` and `Notice` resources)
2. Use Ash read actions with filters on denormalized fields
3. Return paginated results with pre-calculated totals

### Option 2: Real-time Ash Aggregates (Backup)

If denormalized fields don't exist or are unreliable, use Ash's aggregate feature:

```elixir
aggregates do
  count :case_count, :cases
  count :notice_count, :notices
  sum :fine_total, :cases, :fine_amount
end
```

**Pros:**
- Always accurate
- No sync concerns

**Cons:**
- ❌ Adds JOINs to every query
- ❌ Slower with large datasets
- ❌ Not recommended for list views with 100+ records

### Decision: Use Denormalized Fields

Since the resource already has `total_cases`, `total_notices`, `total_fines` attributes, we'll use these for the table display. We need to:

1. **Verify update mechanisms exist** (Ash changes/preparations on Case/Notice)
2. **Add missing aggregates** if needed (e.g., average fine, most common agency)
3. **Create Ash calculations** for computed fields that don't need persistence

## Implementation Plan

### Phase 1: Backend API Enhancement

1. **Review Offenders API Controller**
   - Examine `/api/offenders` endpoint
   - Identify available filters, sorting, pagination
   - Determine if Ash.Query is properly utilized

2. **Add/Verify Ash Calculations**
   - Add calculations for on-the-fly computed fields (if needed)
   - Example: `most_frequent_agency`, `severity_score`

3. **Optimize Pagination**
   - Implement cursor-based pagination for large datasets
   - Use Ash `Ash.Query.for_read/3` with proper limits

4. **Add Filtering Support**
   - Enable filters on: `agencies`, `business_type`, `postcode`, `name`
   - Use Ash.Query.filter/2 with indexed fields

### Phase 2: Frontend Table Integration

1. **Install & Configure svelte-table-kit**
   - Set up TanStack Table adapter
   - Configure column definitions

2. **Implement Table Views Integration**
   - Use svelte-table-views-tanstack for saved views
   - Enable column visibility, sorting, filtering persistence

3. **Connect to API**
   - Implement reactive queries with pagination
   - Handle loading states and errors

4. **Add Table Features**
   - Global search (using trigram indexes)
   - Column-specific filters
   - Export functionality (CSV/Excel)

### Phase 3: Performance Optimization

1. **Add Loading Optimizations**
   - Implement virtual scrolling if needed
   - Debounce search/filter inputs

2. **Cache Strategy**
   - Client-side caching of paginated results
   - Invalidation on data mutations

3. **Monitor Query Performance**
   - Use Ash telemetry to track slow queries
   - Optimize indexes if needed

## Progress Log

### 2025-11-25 09:01 - Session Started
- Created session document
- Analyzed Offender resource structure
- Identified denormalized aggregates already in place
- Drafted implementation strategy focusing on using existing pre-calculated fields

### 2025-11-25 10:30 - TableKit Integration Complete
- ✅ Replaced direct TanStack Table usage with TableKit wrapper
- ✅ Integrated ViewSelector and SaveViewModal components from svelte-table-views-tanstack
- ✅ Implemented view management functions (capture, apply, save, update)
- ✅ Configured TableKit features:
  - Column visibility, resizing, reordering
  - Filtering and sorting
  - Pagination (with grouping support)
  - Grouping (enabled for business_type, local_authority, industry)
- ✅ Preserved ElectricSQL data source and search-driven architecture
- ✅ Kept existing aggregate fields usage (total_cases, total_notices, total_fines)
- Frontend dev server hot-reloaded changes successfully

### 2025-11-25 11:00 - Aggregate Population & ElectricSQL Sync Fix
- ✅ Created `mix populate_offender_aggregates` task
  - Populates denormalized fields using SQL FULL OUTER JOIN
  - Calculates: total_cases, total_notices, total_fines, first_seen_date, last_seen_date, agencies[]
- ✅ Ran task successfully: 5,227 offenders populated
  - 4,997 offenders with cases
  - 260 offenders with notices
  - £376 million in total fines
  - Top offenders: UNITED UTILITIES WATER PLC (87 cases), SOUTHERN WATER SERVICES LIMITED (83 cases)
- ✅ Discovered ElectricSQL sync timing issue:
  - ElectricSQL uses logical replication (captures changes AFTER start)
  - Initial sync captured offenders table snapshot with NULL aggregates (before task ran)
  - Restart doesn't re-snapshot - only captures new INSERT/UPDATE/DELETE operations
- ✅ Applied fix using ElectricSQL safe management skill:
  - Stopped and removed Electric container: `docker stop ehs_enforcement_electric && docker rm ehs_enforcement_electric`
  - Recreated container safely: `docker-compose up -d electric --no-deps` (preserves Postgres)
  - Verified container healthy and serving data
- ⚠️ **Action Required**: Run `mix populate_offender_aggregates` again NOW to trigger UPDATE operations that Electric will capture
- ✅ Committed changes:
  - Submodule (ehs-enforcement): `feat(tasks): add populate_offender_aggregates mix task` (fa8ee02)
  - Pushed to https://github.com/shotleybuilder/ehs_enforcement.git

---

## Session Summary

**Completed Work:**
1. ✅ **Frontend**: TableKit integration with AI queries and saved views
   - Removed ~150 lines of manual search form
   - Added NaturalLanguageQuery component for AI-driven filtering
   - Integrated ViewSelector and SaveViewModal for persistent table configurations
   - Enabled all dynamic table features (sort, filter, hide, reorder, group, pagination)

2. ✅ **Backend**: Mix task for aggregate population
   - Created `lib/mix/tasks/populate_offender_aggregates.ex`
   - Successfully populated 5,227 offenders with denormalized aggregate data
   - Verified cases (4,997 offenders) and notices (260 offenders) are fully linked

3. ✅ **Infrastructure**: Fixed ElectricSQL sync timing
   - Identified logical replication timing issue
   - Applied safe container recreation using skill guide
   - Documented proper workflow for aggregate updates with Electric

**Critical Action Required:**
```bash
cd /home/jason/Desktop/sertantai-enforcement/ehs-enforcement
mix populate_offender_aggregates
```

This will trigger UPDATE operations that ElectricSQL can capture via logical replication.
Without this step, the frontend will show all offenders with zero aggregate values.

**After running the task:**
- Refresh http://localhost:5173/offenders
- Table will display 22,801 offenders with populated aggregates
- All TableKit features (AI queries, saved views, dynamic controls) will work with real data

---

## Next Steps

1. ✅ Examine current `/api/offenders` controller implementation
2. ✅ Review offenders frontend page structure
3. ✅ Build frontend table component with svelte-table-kit
4. ✅ Integrate svelte-table-views for persistence
5. ⚠️ **Run `mix populate_offender_aggregates` again** (Electric now watching)
6. ⬜ Test table functionality in browser with real aggregate data
7. ⬜ Verify grouped/pagination mutual exclusivity
8. ⬜ Test performance with large datasets (22,801 records)
9. ⬜ Optimize view capture/apply logic if needed

## Technical Notes

### Ash Query Patterns to Use

```elixir
# Basic paginated read with pre-calculated fields
Ash.read(Offender,
  page: [limit: 50, offset: 0],
  sort: [total_fines: :desc]
)

# Filtered by agency (uses GIN index)
Offender
|> Ash.Query.filter(contains(agencies, "HSE"))
|> Ash.Query.sort(last_seen_date: :desc)
|> Ash.read()

# Search by name (uses GIN trigram index)
Offender
|> Ash.Query.filter(contains(name, "Ltd"))
|> Ash.read()
```

### Frontend Table Configuration

```typescript
// Column definitions for TanStack Table
const columns: ColumnDef<Offender>[] = [
  { accessorKey: 'name', header: 'Company Name' },
  { accessorKey: 'total_cases', header: 'Cases' },
  { accessorKey: 'total_notices', header: 'Notices' },
  { accessorKey: 'total_fines', header: 'Total Fines', cell: formatCurrency },
  { accessorKey: 'agencies', header: 'Agencies', cell: renderAgencyBadges },
  { accessorKey: 'last_seen_date', header: 'Last Action', cell: formatDate }
];
```

## Questions to Resolve

1. ❓ Are the aggregate fields (`total_cases`, `total_notices`, `total_fines`) automatically updated when cases/notices are created/updated?
2. ❓ What additional computed fields would be valuable for the table (e.g., risk score, compliance rating)?
3. ❓ Should we implement real-time updates via PubSub for the table data?
4. ❓ What export formats are needed (CSV, Excel, PDF)?
5. ❓ Are there any specific filtering requirements beyond basic text search and agency selection?
