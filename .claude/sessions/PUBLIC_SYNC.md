---
session: Public routes data sync strategy
status: closed
opened: 2025-11-19
closed: 2025-11-19
outcome: success
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Public Routes Data Sync Strategy

**Created**: 2025-11-19
**Last Updated**: 2025-11-19 (REVISED - On-Demand Query-Based Caching)
**Status**: Research Complete ✅ (Strategy Revised)
**Related**: `2025-11-19-public-routes-svelte-migration.md` (Phase 2 - Cases)

---

## 📌 Executive Summary (REVISED)

**Question**: How to handle large datasets (40k+ notices, 10k+ cases/offenders) while maintaining offline capability for user-queried data?

**Answer**: **On-Demand Query-Based Caching** using ElectricSQL Changes-Only + Subset Snapshots

**Key Findings** (Updated based on production dataset sizes):
1. ✅ **Notices**: ~40,000 records (production) - **TOO LARGE** for full initial sync
2. ✅ **Cases**: Fewer than notices, still 10k+ - **Better suited** for partial sync
3. ✅ **Offenders**: 10,000s of records - **TOO LARGE** for full sync
4. ✅ **Critical Insight**: Users only need offline access to data they've searched/queried
5. ✅ ElectricSQL supports **changes-only mode** + **on-demand subset snapshots**
6. ✅ **Pattern 5 (Query-Based Caching)** provides best UX for large datasets

**NEW Recommendation**: Implement **Tiered Sync Strategy** tailored to each dataset:
- **Cases** (~2-7k): Hybrid Progressive Sync (recent first, background historical)
- **Notices** (~40k): Query-Based On-Demand Caching (recent baseline + search results)
- **Offenders** (~10k+): Query-Based On-Demand Caching (search results only)

**Result**:
- ⚡ **Fast initial load** (<2 seconds for baseline data)
- 🔍 **Search-driven caching** (sync only what users query)
- 📡 **Smart offline** (users have offline access to their search history)
- 📈 **Scales to 100k+** records without degrading UX

---

## 🎯 Core Question

**How should we handle large datasets in public routes when migrating from LiveView to Svelte?**

Decision factors:
- Offline capability requirements
- Dataset size (cases, notices, offenders)
- User experience (speed, features)
- ElectricSQL capabilities with partial sync
- TanStack Table integration

---

## 📊 Cases Frontend Review - Current State vs Required Features

### **Current Implementation (ElectricSQL POC)**

**Location**: `/frontend/src/routes/cases/+page.svelte` (227 lines)

**What EXISTS**:
✅ Basic list view with card layout
✅ ElectricSQL sync integration
✅ TanStack Query hook (`useCasesQuery()`)
✅ Loading/error states
✅ Empty state handling
✅ Sync status banner
✅ Date formatting
✅ Currency formatting
✅ Display of:
  - Case reference
  - Regulator ID
  - Offence action date
  - Result & action type
  - Fine & costs
  - Breaches
  - Agency ID (truncated)
  - Offender ID (truncated)

**What's MISSING** (compared to LiveView):
❌ **Advanced filtering** (agency, date range, fine range)
❌ **Search functionality** (by offender, reference, location)
❌ **Fuzzy search toggle**
❌ **Sorting** (by date, fine, reference, etc.)
❌ **Pagination** (currently shows all results)
❌ **Page size selector**
❌ **Filter count/preview**
❌ **"Apply Filters" button** (LiveView waits for explicit apply)
❌ **Clear filters/search buttons**
❌ **Table view** (currently card-based only)
❌ **Export functionality** (CSV, detailed CSV, XLSX)
❌ **Navigation to case detail pages** (`/cases/[id]`)
❌ **Detail page** doesn't exist yet
❌ **Back to dashboard button**
❌ **Admin link** (for authenticated admins)

---

### **LiveView Implementation (Target Feature Set)**

**Location**: `/lib/ehs_enforcement_web/live/case_live/index.ex` (664 lines template)

**Complete Feature List**:

**1. Filtering Panel** (Row 1-2, 3x2 grid):
- Agency dropdown (all agencies)
- Date from (date picker)
- Date to (date picker)
- Min fine (£, number input)
- Max fine (£, number input)

**2. Search Bar**:
- Text search across offender names, case references, locations
- Fuzzy search toggle checkbox
- Real-time filter count display ("X cases match")
- "Apply Filters" button (explicit apply action)
- "Clear Filters" button

**3. Table View**:
- Sortable columns:
  - Case Reference
  - Offender
  - Agency
  - Date
  - Result
  - Action Type
  - Fine Amount
  - Costs
  - Breaches (preview)
- Click row to navigate to detail page
- Hover effects

**4. Pagination**:
- Page size selector (20, 50, 100)
- Page navigation (prev/next, page numbers)
- Total count display
- Current page indicator

**5. Header Actions**:
- Back to Dashboard button
- Admin button (if admin user)
- Export CSV button (currently disabled in LiveView)

**6. Real-time Updates**:
- Phoenix PubSub subscription (`case_updates`)
- Auto-refresh when data changes

**7. Performance**:
- Async loading with loading states
- Filter count preview (shows count before applying)
- Limited to 1000 records warning
- Temporary assigns for large datasets

---

## 🔍 Dataset Analysis (REVISED with Production Data)

### Actual Production Database Sizes

**Notices Table** ⚠️ **LARGEST DATASET**:
- **Current (Production)**: ~40,000 records
- Growth: +500-1,000 per year
- 5-year projection: ~45,000-50,000 records
- Average row size: ~2-3 KB
- **Total size**: ~80-120 MB (current), ~90-150 MB (5 years)
- **Sync Strategy**: ❌ **NOT suitable** for full initial sync
- **Recommendation**: Query-based on-demand caching

**Cases Table**:
- Current: ~1,500-2,000 records (fewer than notices)
- Growth: +500-1,000 per year (HSE convictions)
- 5-year projection: ~5,000-7,000 records
- Average row size: ~2-3 KB
- **Total size**: ~3-6 MB (current), ~10-20 MB (5 years)
- **Sync Strategy**: ✅ Hybrid progressive sync (recent first)
- **Recommendation**: Sync last 30 days immediately, older in background

**Offenders Table**:
- Current: ~10,000+ unique offenders (10s of thousands)
- Growth: +200-400 per year (new companies)
- 5-year projection: ~12,000-15,000 offenders
- Average row size: ~1-2 KB (name, address, company info)
- **Total size**: ~10-20 MB (current), ~12-30 MB (5 years)
- **Sync Strategy**: ⚠️ Borderline for full sync
- **Recommendation**: Query-based on-demand caching for searches

**Combined Public Data** (REVISED):
- **Current total**: ~93-146 MB (mostly notices!)
- **5-year projection**: ~112-200 MB
- **Acceptable for full sync**: ❌ **NO** - too large for instant initial load
- **NEW Strategy**: Tiered approach based on dataset size and usage patterns

### IndexedDB Storage Limits

- **Chrome/Edge**: 60% of available disk space (minimum ~50 MB)
- **Firefox**: 50% of available disk space (minimum ~50 MB)
- **Safari**: ~1 GB (with user prompt for more)
- **Our data**: 7-37 MB (well within all limits)

**Conclusion**: Full dataset sync is feasible for this application.

---

## 🤔 Decision Point: ElectricSQL vs API Approach

### **Option A: Full ElectricSQL Sync (Current POC)** ⭐ RECOMMENDED

**Approach**: Sync entire dataset locally, use client-side filtering/sorting

**Pros**:
- ✅ **Truly offline-capable** (zero network dependency after initial sync)
- ✅ **Sub-millisecond queries** (all data in IndexedDB)
- ✅ **Real-time updates** (ElectricSQL syncs changes automatically)
- ✅ **Dataset is small enough** (7-37 MB total)
- ✅ **No server load** for filtering/sorting
- ✅ **Progressive Web App ready** (install as app, works offline)
- ✅ **Consistent with admin patterns** (we're using ElectricSQL elsewhere)
- ✅ **TanStack Table works great** with client-side data

**Cons**:
- ⚠️ **Initial sync time** (~5-10 seconds for full dataset)
- ⚠️ **Client-side filtering complexity** (all logic in frontend)
- ⚠️ **Memory usage** (all data in browser memory when querying)

**Implementation**:
```typescript
// Sync all cases on app load
await syncTable('cases')

// Client-side filtering/sorting via TanStack Table
const filteredData = useMemo(() => {
  return cases
    .filter(c => matchesFilters(c, filters))
    .sort((a, b) => sortFunction(a, b, sortBy, sortDir))
}, [cases, filters, sortBy, sortDir])

// TanStack Table handles pagination, sorting UI
```

---

### **Option B: Phoenix API Only (Like Dashboard)**

**Approach**: Server-side everything, no local sync

**Pros**:
- ✅ **Server-side filtering/sorting/pagination** (simpler frontend)
- ✅ **Fast with any dataset size** (database handles queries)
- ✅ **Follows dashboard patterns** (consistency)
- ✅ **No initial sync wait**

**Cons**:
- ❌ **Not offline-capable** (requires network)
- ❌ **Network latency** for each filter/sort/page change
- ❌ **Server load** (every query hits Phoenix/PostgreSQL)
- ❌ **Abandons ElectricSQL** (POC work wasted)
- ❌ **Doesn't match local-first architecture**

---

### **Option C: Hybrid (Partial Sync)**

**Approach**: Sync recent/filtered subset, fallback to API

**Pros**:
- ✅ **Best of both worlds** (offline for recent data)
- ✅ **Smaller initial sync** (e.g., last 30 days)
- ✅ **API for deep history** (older data on demand)

**Cons**:
- ❌ **Complex logic** (when to use local vs API?)
- ❌ **Inconsistent UX** (sometimes fast, sometimes slow)
- ❌ **Harder to maintain** (two data paths)
- ❌ **Partial offline** (confusing to users)

---

## 🎯 Recommendation: Full ElectricSQL Sync (Option A)

**Rationale**:
1. **Dataset is small** (7-37 MB) - no performance concerns
2. **Offline capability is valuable** for this use case (enforcement data lookup in field)
3. **TanStack Table excels** at client-side data management
4. **Real-time sync** provides better UX than API polling
5. **Aligns with local-first architecture** we're building

**Trade-offs Accepted**:
- Initial sync time (5-10 seconds) - acceptable for public data
- Client-side filtering logic - TanStack Table helps significantly
- Memory usage - negligible with this dataset size

---

## 📚 TanStack Table Research

**Documentation**: https://tanstack.com/table/latest

### Overview

TanStack Table (formerly React Table) is a **headless UI library** for building tables. It provides:
- Column definitions
- Sorting
- Filtering
- Pagination
- Row selection
- Virtualization (for large datasets)
- **Framework agnostic** core with Svelte adapter

### Key Features for Our Use Case

**1. Headless Design**:
- No built-in UI components
- Full control over markup/styling
- Bring your own Tailwind CSS styling
- Perfect for matching existing design

**2. Client-Side Data Management**:
```typescript
import { createSvelteTable } from '@tanstack/svelte-table'

const table = createSvelteTable({
  data,           // Our cases array from ElectricSQL
  columns,        // Column definitions
  getCoreRowModel: getCoreRowModel(),
  getSortedRowModel: getSortedRowModel(),
  getFilteredRowModel: getFilteredRowModel(),
  getPaginationRowModel: getPaginationRowModel(),
})
```

**3. Column Definitions**:
```typescript
const columns = [
  {
    accessorKey: 'case_reference',
    header: 'Case Reference',
    cell: info => info.getValue(),
    enableSorting: true,
    enableFiltering: true,
  },
  {
    accessorKey: 'offence_fine',
    header: 'Fine',
    cell: info => formatCurrency(info.getValue()),
    enableSorting: true,
    sortingFn: 'basic', // number sorting
  },
  // ... more columns
]
```

**4. Built-in Sorting**:
- Click column headers to sort
- Multi-column sorting
- Custom sorting functions
- Ascending/descending toggle

**5. Built-in Filtering**:
- Global filter (search across all columns)
- Column-specific filters
- Custom filter functions
- Debounced filter input

**6. Built-in Pagination**:
- Page size control
- Page navigation
- Total pages calculation
- Current page tracking

**7. Performance**:
- Virtual scrolling for 10k+ rows
- Memoized calculations
- Efficient re-renders
- **Our dataset**: No virtualization needed (small enough)

### Installation

```bash
npm install @tanstack/svelte-table
```

### Example Implementation

```svelte
<script lang="ts">
  import { createSvelteTable, getCoreRowModel, getSortedRowModel,
           getFilteredRowModel, getPaginationRowModel } from '@tanstack/svelte-table'
  import { writable } from 'svelte/store'

  // Data from ElectricSQL
  const casesQuery = useCasesQuery()
  $: data = $casesQuery.data || []

  // Column definitions
  const columns = [
    { accessorKey: 'case_reference', header: 'Case Reference' },
    { accessorKey: 'offence_action_date', header: 'Date' },
    { accessorKey: 'offence_fine', header: 'Fine' },
  ]

  // Table instance
  const table = createSvelteTable({
    get data() { return data },
    columns,
    getCoreRowModel: getCoreRowModel(),
    getSortedRowModel: getSortedRowModel(),
    getFilteredRowModel: getFilteredRowModel(),
    getPaginationRowModel: getPaginationRowModel(),
  })
</script>

<table>
  <thead>
    {#each $table.getHeaderGroups() as headerGroup}
      <tr>
        {#each headerGroup.headers as header}
          <th on:click={header.column.getToggleSortingHandler()}>
            {header.column.columnDef.header}
            {#if header.column.getIsSorted()}
              {header.column.getIsSorted() === 'asc' ? '↑' : '↓'}
            {/if}
          </th>
        {/each}
      </tr>
    {/each}
  </thead>
  <tbody>
    {#each $table.getRowModel().rows as row}
      <tr>
        {#each row.getVisibleCells() as cell}
          <td>{cell.renderValue()}</td>
        {/each}
      </tr>
    {/each}
  </tbody>
</table>

<!-- Pagination Controls -->
<div>
  <button on:click={() => $table.previousPage()}>Previous</button>
  <span>Page {$table.getState().pagination.pageIndex + 1} of {$table.getPageCount()}</span>
  <button on:click={() => $table.nextPage()}>Next</button>
</div>
```

### Benefits for Our Cases Page

1. **Handles all table logic**:
   - ✅ Sorting (click column headers)
   - ✅ Filtering (global search + column filters)
   - ✅ Pagination (built-in state management)
   - ✅ Row selection (if needed for bulk actions)

2. **Works perfectly with ElectricSQL**:
   - Data is reactive (Svelte stores)
   - Updates automatically when sync changes data
   - No API calls needed for sorting/filtering

3. **Tailwind CSS friendly**:
   - Complete control over styling
   - Use our existing design system
   - Match LiveView table design

4. **Type-safe**:
   - Full TypeScript support
   - Type-safe column definitions
   - Autocomplete in IDE

### Implementation Plan with TanStack Table

**Step 1**: Define columns matching LiveView table
```typescript
const columnDefs = [
  { accessorKey: 'case_reference', header: 'Reference', enableSorting: true },
  { accessorKey: 'offender_name', header: 'Offender', enableSorting: true },
  { accessorKey: 'agency_name', header: 'Agency', enableSorting: true },
  { accessorKey: 'offence_action_date', header: 'Date', enableSorting: true },
  { accessorKey: 'offence_result', header: 'Result' },
  { accessorKey: 'offence_action_type', header: 'Action Type' },
  { accessorKey: 'offence_fine', header: 'Fine', enableSorting: true },
  { accessorKey: 'offence_costs', header: 'Costs' },
  { accessorKey: 'offence_breaches', header: 'Breaches' },
]
```

**Step 2**: Implement custom filters
```typescript
// Global search filter
const globalFilter = writable('')

// Agency filter
const agencyFilter = writable('')

// Date range filter
const dateFromFilter = writable('')
const dateToFilter = writable('')

// Fine range filter
const minFineFilter = writable(null)
const maxFineFilter = writable(null)

// Custom filter function
const customFilterFn = (row, columnId, filterValue) => {
  // Apply all filters
  if (agencyFilter && row.agency_id !== agencyFilter) return false
  if (dateFromFilter && row.offence_action_date < dateFromFilter) return false
  if (dateToFilter && row.offence_action_date > dateToFilter) return false
  if (minFineFilter && row.offence_fine < minFineFilter) return false
  if (maxFineFilter && row.offence_fine > maxFineFilter) return false
  return true
}
```

**Step 3**: Build table UI with Tailwind
- Match LiveView design
- Add sort indicators
- Add filter inputs
- Add pagination controls

---

## 🏗️ Proposed Architecture: ElectricSQL + TanStack Table

### Data Flow

```
PostgreSQL (Source of Truth)
    ↓
ElectricSQL (Real-time sync)
    ↓
TanStack DB (IndexedDB persistence)
    ↓
Svelte Store (Reactive state)
    ↓
TanStack Table (UI state management)
    ↓
Svelte Components (Presentation)
```

### Key Components

**1. Sync Layer** (ElectricSQL):
- Syncs entire `cases` table on app load
- Real-time updates via shape streams
- Persists to IndexedDB
- Updates Svelte store automatically

**2. Data Layer** (TanStack Query):
- `useCasesQuery()` reads from Svelte store
- Provides loading/error states
- Caches results
- Invalidates on sync updates

**3. Table Layer** (TanStack Table):
- Receives data from query
- Manages sorting state
- Manages filtering state
- Manages pagination state
- Provides row models

**4. UI Layer** (Svelte):
- Renders table with Tailwind CSS
- Handles user interactions
- Updates table state
- Shows loading/error states

### Performance Characteristics

**Initial Load**:
- ElectricSQL sync: ~5-10 seconds (7 MB data)
- IndexedDB write: ~1-2 seconds
- Store update: ~100ms
- Table render: ~50-100ms (1,500 rows)
- **Total**: ~6-13 seconds first time, instant on subsequent visits

**Filtering/Sorting**:
- TanStack Table computation: ~10-50ms (client-side)
- Re-render: ~20-50ms
- **Total**: ~30-100ms (instant feel)

**Pagination**:
- State update: ~5ms
- Re-render: ~20-50ms
- **Total**: ~25-55ms (instant)

**Comparison to API approach**:
- API request: 100-500ms (network latency)
- Server processing: 50-200ms
- Response parsing: 10-50ms
- Re-render: 20-50ms
- **Total**: 180-800ms (noticeable delay)

**Winner**: ElectricSQL + TanStack Table (3-10x faster)

---

## 📝 REVISED Implementation Checklist

### Phase 2A: Sync Infrastructure (All Routes)
- [ ] **Create SearchShapeManager utility** (`lib/electric/search-shape-manager.ts`)
  - [ ] Shape lifecycle management
  - [ ] LRU cache eviction
  - [ ] Memory management (max 10 shapes)
  - [ ] Cache key generation
- [ ] **Create sync utilities** for each dataset:
  - [ ] `lib/electric/sync-cases.ts` (Hybrid Progressive)
  - [ ] `lib/electric/sync-notices.ts` (Query-Based)
  - [ ] `lib/electric/sync-offenders.ts` (Query-Based)

### Phase 2B: Cases Route (~2-7k records) - Hybrid Progressive Sync
- [ ] **Sync Setup**:
  - [ ] Implement recent cases sync (last 30 days)
  - [ ] Implement background historical sync
  - [ ] Progress indicator for background sync
- [ ] **Frontend - TanStack Table**:
  - [ ] Install `@tanstack/svelte-table`
  - [ ] Define column definitions (9 columns)
  - [ ] Create table component
  - [ ] Filtering UI (agency, date range, fine range)
  - [ ] Global search with fuzzy toggle
  - [ ] Sorting (all columns)
  - [ ] Pagination (20/50/100 per page)
- [ ] **Detail Page**:
  - [ ] `/cases/[id]/+page.svelte`
  - [ ] Related offender/notices/legislation
- [ ] **Testing**:
  - [ ] Initial load performance (<2s)
  - [ ] Background sync completion (7-10s)
  - [ ] Offline access (full dataset)

### Phase 3: Notices Route (~40k records) - Query-Based On-Demand Caching
- [ ] **Sync Setup**:
  - [ ] Changes-only stream initialization
  - [ ] Baseline sync (100 recent notices)
  - [ ] Search-triggered subset sync
  - [ ] Search cache management (max 10 searches)
- [ ] **Frontend - TanStack Table**:
  - [ ] Table component for notices
  - [ ] Search input with live filtering
  - [ ] Filter UI (agency, date range, notice type)
  - [ ] Display baseline + search results
  - [ ] "Search to load more" prompt
  - [ ] Offline indicator for cached searches
- [ ] **Detail Page**:
  - [ ] `/notices/[id]/+page.svelte`
  - [ ] Related case/offender info
- [ ] **Testing**:
  - [ ] Initial load (<2s, 100 records)
  - [ ] Search performance (2-5s first, instant repeat)
  - [ ] Memory management (evict old searches)

### Phase 4: Offenders Route (~10k+ records) - Query-Based On-Demand Caching
- [ ] **Sync Setup**:
  - [ ] Changes-only stream only (no baseline)
  - [ ] Search-triggered sync (company name, number)
  - [ ] Search cache (LRU)
- [ ] **Frontend - Search-First UI**:
  - [ ] Empty state with search prompt
  - [ ] Search input (primary interaction)
  - [ ] Results table (TanStack Table)
  - [ ] Cached search indicator
- [ ] **Detail Page**:
  - [ ] `/offenders/[id]/+page.svelte`
  - [ ] Related cases/notices
  - [ ] Company info, history
- [ ] **Testing**:
  - [ ] Search performance (1-3s first, instant repeat)
  - [ ] Cache hit rate
  - [ ] Offline search history

### Phase 5: Shared Components & Polish
- [ ] **Sync Status Indicators**:
  - [ ] Global sync progress bar
  - [ ] Per-page sync status
  - [ ] Offline mode indicator
  - [ ] Cached search badges
- [ ] **Performance Optimization**:
  - [ ] Virtual scrolling for large result sets (TanStack Virtual)
  - [ ] Lazy loading of detail pages
  - [ ] IndexedDB query optimization
- [ ] **Accessibility**:
  - [ ] WCAG 2.1 AA compliance
  - [ ] Keyboard navigation
  - [ ] Screen reader support
- [ ] **Mobile Responsive**:
  - [ ] Table → card view on mobile
  - [ ] Touch-friendly filters
  - [ ] Reduced initial sync on mobile networks

### Phase 6: Testing & Validation
- [ ] **Performance Testing**:
  - [ ] Initial load times (each route)
  - [ ] Search performance (first vs repeat)
  - [ ] Background sync impact
  - [ ] Memory usage over time
- [ ] **Offline Testing**:
  - [ ] Full offline mode (cases)
  - [ ] Partial offline (notices, offenders)
  - [ ] Sync reconnection after offline
- [ ] **Load Testing**:
  - [ ] 100k records (future-proof)
  - [ ] Multiple concurrent searches
  - [ ] Shape eviction behavior

---

## 🎯 FINAL Decision: Tiered Sync Strategy

**Rationale Summary**:
1. ✅ **Cases**: Small dataset (2-7k) → Hybrid Progressive Sync for full offline
2. ✅ **Notices**: Large dataset (40k) → Query-Based Caching for instant load
3. ✅ **Offenders**: Medium dataset (10k+) → Query-Based Caching for search-driven UX
4. ✅ **User Insight**: Users only need offline access to searched data, not full dataset
5. ✅ **Performance**: <2s initial load for all routes
6. ✅ **Scalability**: Patterns work with 100k+ records
7. ✅ **Memory**: Active shape management prevents bloat

**Implementation Priority**:
1. **Phase 2B**: Cases (Hybrid Progressive) - **Start Here** ⭐
2. **Phase 3**: Notices (Query-Based) - Validates pattern for large datasets
3. **Phase 4**: Offenders (Query-Based) - Reuse notices pattern
4. **Phase 5-6**: Polish and testing

---

## 🔬 ElectricSQL Progressive Loading Patterns (Research)

### Pattern 1: Subset Shapes with WHERE Clauses ⭐ **RECOMMENDED FOR CASES**

**Concept**: Define multiple shapes with different filters, sync only what's needed

**Example Use Cases**:
- Recent data first (last 30 days)
- High-priority items
- User-specific data
- Paginated ranges

**HTTP API**:
```bash
# Sync recent cases first (last 30 days)
GET /v1/shape?table=cases&where=offence_action_date > '2024-10-19'&offset=-1

# Then sync older data in background
GET /v1/shape?table=cases&where=offence_action_date <= '2024-10-19'&offset=-1
```

**TypeScript Client**:
```typescript
// Initial sync: Recent cases only
const recentShape = new ShapeStream({
  url: 'http://localhost:3001/v1/shape',
  params: {
    table: 'cases',
    where: "offence_action_date > '2024-10-19'"
  }
})

// Background sync: Historical cases
setTimeout(() => {
  const historicalShape = new ShapeStream({
    url: 'http://localhost:3001/v1/shape',
    params: {
      table: 'cases',
      where: "offence_action_date <= '2024-10-19'"
    }
  })
}, 5000) // Wait 5 seconds before loading history
```

**Benefits**:
- ✅ Fast initial load (only recent data)
- ✅ Progressive enhancement (historical data loads in background)
- ✅ User can interact immediately
- ✅ Still fully offline after complete sync

---

### Pattern 2: Subset Snapshots with Pagination (On-Demand Loading)

**Concept**: Use `log=changes_only` with subset snapshots for on-demand pagination

**HTTP API**:
```bash
# Step 1: Subscribe to changes only (no initial snapshot)
GET /v1/shape?table=cases&log=changes_only&offset=now

# Step 2: Fetch first page on demand
GET /v1/shape?table=cases&subset__limit=50&subset__offset=0&subset__order_by=offence_action_date DESC

# Step 3: Fetch next page when user scrolls
GET /v1/shape?table=cases&subset__limit=50&subset__offset=50&subset__order_by=offence_action_date DESC
```

**TypeScript Pattern**:
```typescript
// Subscribe to changes first
const changesStream = new ShapeStream({
  url: 'http://localhost:3001/v1/shape',
  params: {
    table: 'cases',
    log: 'changes_only',
    offset: 'now'
  }
})

// Fetch pages on demand
async function fetchPage(page: number, pageSize: number) {
  const response = await fetch(
    `http://localhost:3001/v1/shape?` +
    `table=cases&` +
    `subset__limit=${pageSize}&` +
    `subset__offset=${page * pageSize}&` +
    `subset__order_by=offence_action_date DESC`
  )
  return response.json()
}

// User scrolls to page 2
const page2Data = await fetchPage(2, 50)
```

**Benefits**:
- ✅ Zero initial sync time (starts from now)
- ✅ Fetch only visible data
- ✅ Real-time updates for new cases
- ❌ Requires network for pagination
- ❌ Not fully offline

---

### Pattern 3: Windowed Queries (PGlite + ElectricSQL)

**Concept**: Sync all data locally, use SQL window queries for pagination

**From Linearlite Example** (100k issues, 150MB dataset):
- Sync entire dataset to PGlite (in-browser Postgres)
- Defer index creation until after sync
- Use SQL LIMIT/OFFSET for fast pagination
- "Windowed live queries" for reactive updates

**Implementation**:
```typescript
// Sync everything (happens once, cached in IndexedDB)
const fullShape = new ShapeStream({
  url: 'http://localhost:3001/v1/shape',
  params: { table: 'cases' }
})

// Query with SQL pagination (instant on local DB)
const page1 = await db.query(`
  SELECT * FROM cases
  WHERE offence_action_date > ?
  ORDER BY offence_action_date DESC
  LIMIT 50 OFFSET 0
`, [filterDate])

// TanStack Table works on this windowed result
const table = createSvelteTable({
  data: page1.rows,
  columns,
  // ... pagination handled by TanStack Table
})
```

**Benefits**:
- ✅ Instant pagination after initial sync
- ✅ Complex SQL queries supported
- ✅ Fully offline
- ✅ Works with 100k+ rows (proven)
- ⚠️ Initial sync time (5-10 seconds for 7-37 MB)

---

### Pattern 4: Hybrid Approach (Best of All Worlds) ⭐ **BEST FOR OUR USE CASE**

**Concept**: Combine multiple patterns for optimal UX

**Strategy**:
1. **Immediate**: Sync recent cases (last 30 days) - ~500 records, <1MB, instant load
2. **Background**: Sync older cases while user browses recent data
3. **Lazy**: Use subset snapshots for rarely-accessed historical data
4. **Offline**: Everything synced is available offline

**Implementation**:
```typescript
// Phase 1: Sync recent data immediately (priority shape)
const recentShape = syncShape({
  table: 'cases',
  where: "offence_action_date > CURRENT_DATE - INTERVAL '30 days'",
  priority: 'high' // Custom app logic
})

// Wait for recent data
await recentShape.synced()

// User can now interact with recent cases (instant UI)
setReady(true)

// Phase 2: Sync rest in background (low priority)
const historicalShape = syncShape({
  table: 'cases',
  where: "offence_action_date <= CURRENT_DATE - INTERVAL '30 days'",
  priority: 'low'
})

// Phase 3: Historical data loads progressively
historicalShape.subscribe(({ rows }) => {
  // TanStack Table automatically updates as more data arrives
  // User doesn't notice - just sees more results when scrolling back
})
```

**User Experience**:
1. **0-1s**: App loads, shows "Syncing recent cases..." (spinner)
2. **1-2s**: Recent cases appear (last 30 days), user can interact immediately
3. **2-10s**: Background: Older cases sync silently, table grows
4. **10s+**: Fully offline-capable with complete dataset

**Benefits**:
- ✅ **Fast time-to-interactive** (<2 seconds for recent data)
- ✅ **Progressive enhancement** (more data appears as sync completes)
- ✅ **Fully offline** after complete sync
- ✅ **Real-time updates** for new cases
- ✅ **Handles unlimited dataset sizes** (sync more in background)

---

### Pattern 5: Query-Based On-Demand Caching ⭐ **BEST FOR LARGE DATASETS (40k+)**

**Concept**: Only sync data users search for, maintain offline access to their query history

**Problem Solved**: 40,000 notices = 80-120 MB - too large for instant initial load

**Solution**: Changes-only mode + subset snapshots triggered by user searches

**Implementation**:

```typescript
// Step 1: Subscribe to changes only (no initial snapshot)
const noticesChangesStream = new ShapeStream({
  url: 'http://localhost:3001/v1/shape',
  params: {
    table: 'notices',
    log: 'changes_only',
    offset: 'now'
  }
})

// Step 2: Baseline sync (recent 100 notices for initial load)
const recentNotices = await syncShape({
  table: 'notices',
  where: "notice_date >= date('now', '-30 days')",
  orderBy: 'notice_date DESC',
  limit: 100
})

// User can interact now (0-2 seconds, only 100 records)

// Step 3: When user searches, sync matching results
async function handleSearch(searchTerm: string, filters: FilterState) {
  // Build WHERE clause from search + filters
  const whereClause = buildWhereClause(searchTerm, filters)

  // Sync subset matching search
  const searchResults = await syncShape({
    table: 'notices',
    where: whereClause,
    orderBy: 'notice_date DESC',
    limit: 500 // Reasonable result cap
  })

  // Now available offline: baseline + all search results
  // User can re-run searches offline if data was previously synced
}

// Step 4: Dispose of old search shapes to save memory
function disposeOldSearches() {
  // Keep last 5 searches in cache, dispose older ones
  oldShapes.forEach(shape => shape.unsubscribe())
}
```

**User Experience**:
1. **0-2s**: App loads, shows 100 recent notices (instant interaction)
2. **User searches**: "ABC Ltd" → syncs matching notices (~200 records, 1-2s)
3. **Offline**: User can now re-search "ABC Ltd" without network
4. **Subsequent searches**: Each search syncs and caches its results
5. **Memory management**: Dispose old searches, keep recent 5-10 cached

**Benefits**:
- ✅ **Instant initial load** (<2 seconds, only 100 records)
- ✅ **Scales to 100k+** records (only sync what's queried)
- ✅ **Smart offline** (users have their search history available)
- ✅ **Low memory** (dispose old searches, keep active ones)
- ✅ **Real-time updates** for new notices (changes-only stream)
- ✅ **Bandwidth efficient** (no massive initial sync)

**Trade-offs**:
- ⚠️ **Search requires network** (first time for each query)
- ⚠️ **Partial offline** (not all data, just queried data)
- ⚠️ **Shape management** (need to track and dispose shapes)

**When to Use**:
- ✅ Datasets > 10k records
- ✅ Users search/filter frequently
- ✅ Users don't need "all data" offline
- ✅ Query-driven workflows (notices, offenders)

---

## 🎯 REVISED Recommendation: Tiered Sync Strategy

### Strategy 1: Cases (~2-7k records) - Hybrid Progressive Sync ✅

**Rationale**: Small enough for full sync, use progressive loading for fast initial UX

**Sync Strategy**:

```typescript
// cases-sync.ts
export async function syncCases() {
  // Phase 1: Recent cases (high priority)
  const recentCases = await syncShape({
    table: 'cases',
    where: "offence_action_date >= date('now', '-30 days')",
  })

  // User can interact now (~500 records, <1MB, ~1-2s sync)

  // Phase 2: Historical cases (background, low priority)
  setTimeout(async () => {
    await syncShape({
      table: 'cases',
      where: "offence_action_date < date('now', '-30 days')",
    })
    // Complete dataset now available offline
  }, 2000)
}
```

**TanStack Table Integration**:
```typescript
// All data reactive via Svelte store
$: data = $casesStore // Grows as shapes sync

// TanStack Table handles pagination/filtering on available data
const table = createSvelteTable({
  get data() { return data },
  columns,
  getCoreRowModel: getCoreRowModel(),
  getSortedRowModel: getSortedRowModel(),
  getFilteredRowModel: getFilteredRowModel(),
  getPaginationRowModel: getPaginationRowModel(),
})

// As more data syncs, table automatically updates
```

**Performance**:
- **Initial load**: 1-2 seconds (recent cases only)
- **Background sync**: 5-8 seconds (historical cases)
- **Total time to full offline**: ~7-10 seconds
- **Subsequent loads**: Instant (cached in IndexedDB)
- **Filtering/sorting**: 30-100ms (client-side)

**Offline Capability**: ✅ **Full** (all cases available offline after background sync)

---

### Strategy 2: Notices (~40k records) - Query-Based On-Demand Caching 🔍

**Rationale**: Too large for full sync (80-120 MB), users only need searched/filtered results offline

**Sync Strategy**:

```typescript
// notices-sync.ts
export async function initNotices() {
  // Step 1: Subscribe to real-time changes only (no snapshot)
  const changesStream = new ShapeStream({
    url: 'http://localhost:3001/v1/shape',
    params: {
      table: 'notices',
      log: 'changes_only',
      offset: 'now'
    }
  })

  // Step 2: Baseline sync (recent 100 for quick interaction)
  const baseline = await syncShape({
    table: 'notices',
    where: "notice_date >= date('now', '-30 days')",
    orderBy: 'notice_date DESC',
    limit: 100
  })

  // User can interact now (<2s, only 100 records)
  return { changesStream, baseline }
}

// Track active search shapes for memory management
const activeSearchShapes = new Map<string, ShapeSubscription>()
const MAX_CACHED_SEARCHES = 10

export async function searchNotices(
  searchTerm: string,
  filters: FilterState
) {
  // Build unique cache key
  const cacheKey = buildCacheKey(searchTerm, filters)

  // Check if already synced
  if (activeSearchShapes.has(cacheKey)) {
    return getLocalResults(cacheKey) // Instant offline access
  }

  // Build WHERE clause from search + filters
  const whereClause = buildNoticeWhereClause(searchTerm, filters)

  // Sync matching subset
  const searchShape = await syncShape({
    table: 'notices',
    where: whereClause,
    orderBy: 'notice_date DESC',
    limit: 500 // Cap results for performance
  })

  // Cache this search
  activeSearchShapes.set(cacheKey, searchShape)

  // Dispose old searches if over limit
  if (activeSearchShapes.size > MAX_CACHED_SEARCHES) {
    const oldestKey = activeSearchShapes.keys().next().value
    activeSearchShapes.get(oldestKey)?.unsubscribe()
    activeSearchShapes.delete(oldestKey)
  }

  return getLocalResults(cacheKey)
}
```

**TanStack Table Integration**:
```typescript
// Data source: baseline + search results
$: data = [...$baselineNotices, ...$searchResults]

// TanStack Table handles UI (pagination, sorting, display)
const table = createSvelteTable({
  get data() { return data },
  columns,
  getCoreRowModel: getCoreRowModel(),
  getSortedRowModel: getSortedRowModel(),
  getPaginationRowModel: getPaginationRowModel(),
})
```

**Performance**:
- **Initial load**: <2 seconds (100 baseline records)
- **First search**: 2-5 seconds (sync matching results, network required)
- **Repeat searches**: Instant (cached offline)
- **Subsequent loads**: Instant (baseline + cached searches in IndexedDB)

**Offline Capability**: ⚠️ **Partial** (baseline + search history available offline)

**Trade-off Accepted**: Users get instant initial load + offline access to their search history, not full dataset

---

### Strategy 3: Offenders (~10k+ records) - Query-Based On-Demand Caching 🔍

**Rationale**: Borderline for full sync, query-driven use case (search by company name)

**Sync Strategy**:

```typescript
// offenders-sync.ts
export async function initOffenders() {
  // Step 1: Subscribe to changes only
  const changesStream = new ShapeStream({
    url: 'http://localhost:3001/v1/shape',
    params: {
      table: 'offenders',
      log: 'changes_only',
      offset: 'now'
    }
  })

  // Step 2: No baseline sync for offenders (pure search-driven)
  // User starts with empty table, searches to populate

  return { changesStream }
}

// Cache search results
const offenderSearchCache = new Map<string, OffenderSearchResult>()

export async function searchOffenders(searchTerm: string) {
  const cacheKey = searchTerm.toLowerCase()

  // Return cached results if available (instant)
  if (offenderSearchCache.has(cacheKey)) {
    return offenderSearchCache.get(cacheKey)
  }

  // Sync matching offenders
  const results = await syncShape({
    table: 'offenders',
    where: `name ILIKE '%${searchTerm}%' OR company_number LIKE '%${searchTerm}%'`,
    orderBy: 'name ASC',
    limit: 200
  })

  // Cache for offline use
  offenderSearchCache.set(cacheKey, results)

  return results
}
```

**Performance**:
- **Initial load**: Instant (no baseline, show empty search prompt)
- **First search**: 1-3 seconds (sync matching offenders)
- **Repeat searches**: Instant (cached offline)

**Offline Capability**: ⚠️ **Search History Only** (cached search results available offline)

---

## 📊 Strategy Comparison Matrix

| Dataset | Records | Size | Strategy | Initial Load | Full Offline | Trade-offs |
|---------|---------|------|----------|--------------|--------------|------------|
| **Cases** | ~2-7k | 3-20 MB | Hybrid Progressive | 1-2s (recent) | ✅ Yes (7-10s) | Best UX, full offline after background sync |
| **Notices** | ~40k | 80-150 MB | Query-Based Cache | <2s (100) | ⚠️ Partial | Fast load, only search history offline |
| **Offenders** | ~10k+ | 10-30 MB | Query-Based Cache | Instant (0) | ⚠️ Partial | Pure search-driven, no baseline needed |

### Key Decision Factors

**When to use Hybrid Progressive Sync**:
- ✅ Dataset < 10k records
- ✅ Users need full dataset offline
- ✅ Browse-heavy workflows (exploring data)
- ✅ Dataset size < 20-30 MB

**When to use Query-Based On-Demand Caching**:
- ✅ Dataset > 10k records
- ✅ Search-driven workflows
- ✅ Users don't need full dataset offline
- ✅ Dataset size > 30 MB
- ✅ Memory constraints matter

---

## 🏗️ Implementation Architecture

### Data Flow (Query-Based Pattern)

```
User Action: Search "ABC Ltd"
    ↓
Build WHERE clause from search + filters
    ↓
Check local cache (activeSearchShapes Map)
    ↓
    ├─ Cache Hit → Return instant results (offline)
    ↓
    └─ Cache Miss → Sync subset from ElectricSQL
           ↓
       Store in IndexedDB
           ↓
       Cache shape subscription
           ↓
       Return results + enable offline access
```

### Memory Management Pattern

```typescript
// Shape lifecycle management
class SearchShapeManager {
  private shapes = new Map<string, ShapeSubscription>()
  private readonly MAX_SHAPES = 10

  async getOrSync(cacheKey: string, syncFn: () => Promise<Shape>) {
    // Return cached if available
    if (this.shapes.has(cacheKey)) {
      return this.getLocalData(cacheKey)
    }

    // Sync new shape
    const shape = await syncFn()
    this.shapes.set(cacheKey, shape)

    // Evict oldest if over limit (LRU-style)
    if (this.shapes.size > this.MAX_SHAPES) {
      const oldestKey = this.shapes.keys().next().value
      await this.disposeShape(oldestKey)
    }

    return this.getLocalData(cacheKey)
  }

  async disposeShape(cacheKey: string) {
    const shape = this.shapes.get(cacheKey)
    if (shape) {
      shape.unsubscribe() // Stop sync, clean up resources
      this.shapes.delete(cacheKey)
      // Note: Data remains in IndexedDB for offline access
    }
  }
}
```

---

### Scaling to 100k+ Records (Future-Proof)

If dataset grows significantly (10x our current size):

**Option 1: Lazy Load by Date Range**
```typescript
// Only sync last year by default
syncShape({
  table: 'cases',
  where: "offence_action_date >= date('now', '-1 year')"
})

// Fetch older on demand
async function loadOlderCases(year: number) {
  await syncShape({
    table: 'cases',
    where: `strftime('%Y', offence_action_date) = '${year}'`
  })
}
```

**Option 2: Virtual Scrolling**
- Use TanStack Virtual for rendering 100k+ rows
- Sync all data (100k rows = ~30-50MB, acceptable)
- Render only visible rows (instant scroll)
- Linearlite proves this works (100k issues, 150MB)

---

## 📋 Updated Implementation Checklist

### Phase 2A: Progressive Sync Setup
- [ ] Create shape sync utilities (`lib/electric/sync-cases.ts`)
- [ ] Implement priority sync (recent first, historical second)
- [ ] Add sync progress UI (progress bar for background sync)
- [ ] Test sync performance (measure initial vs background sync times)

### Phase 2B: Frontend - TanStack Table (No changes from previous plan)
- [ ] Install `@tanstack/svelte-table`
- [ ] Define column definitions
- [ ] Create table component skeleton
- [ ] Test basic rendering

### Phase 2C-H: (Same as previous plan)
- [ ] Filtering UI
- [ ] Sorting UI
- [ ] Pagination UI
- [ ] Table styling
- [ ] Detail page
- [ ] Polish

---

## 🧠 Key Paradigm Shift: From "Sync Everything" to "Sync What Matters"

### Original Assumption (Incorrect)
- ✅ Sync entire dataset for full offline capability
- ⚠️ Acceptable for small datasets (cases)
- ❌ **Fails** for large datasets (40k notices = 80-120 MB initial load)

### New Understanding (Correct)
- ✅ **Users don't need ALL data offline**
- ✅ **Users need THEIR data offline** (what they've searched/queried)
- ✅ **Different datasets need different strategies**
- ✅ **Query-based caching** provides better UX for large datasets

### Real-World User Behavior
1. **User opens app**: Wants to see recent activity (not all 40k notices)
2. **User searches**: "Show me ABC Ltd violations" → Sync only matching records
3. **User goes offline**: Can re-run their previous searches (cached)
4. **User doesn't need**: Full 40k notices for "just in case" offline browsing

### Technical Benefits
- ⚡ **Instant initial load** (<2s vs 30-60s for full sync)
- 💾 **Lower memory usage** (10 cached searches vs 40k full dataset)
- 🔍 **Better search UX** (progressive results, not "wait for full sync first")
- 📡 **Smart offline** (users naturally build their own offline cache through usage)

### Implementation Patterns Discovered

**Pattern 5: Query-Based On-Demand Caching**
- Subscribe to changes-only stream (real-time updates, no snapshot)
- Optional baseline sync (100 recent records for quick start)
- Sync subsets on user searches (cache results)
- Evict old searches (LRU, keep 10 most recent)
- **Result**: Fast initial load + offline search history

**Pattern 4: Hybrid Progressive Sync** (still valid for small datasets)
- Sync recent data first (last 30 days)
- Background sync historical data
- **Result**: Fast initial load + full offline capability

### Recommendation Matrix (Final)

```
Dataset Size     Strategy                  Initial Load    Full Offline
─────────────────────────────────────────────────────────────────────────
< 10k records    Hybrid Progressive        1-2s            ✅ Yes (10s)
10k-50k records  Query-Based Caching       <2s             ⚠️  Partial
> 50k records    Query-Based Caching       <2s             ⚠️  Partial
```

---

**Last Updated**: 2025-11-19 (REVISED - Tiered Strategy with Query-Based Caching)
**Status**: Ready to implement Phase 2B (Cases) with Hybrid Progressive Sync
**Next Research**: ElectricSQL shape disposal patterns and memory profiling
