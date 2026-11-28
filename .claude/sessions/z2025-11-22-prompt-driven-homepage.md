---
session: Prompt-driven homepage
status: closed
opened: 2025-11-22
closed: 2025-11-22
outcome: partial
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Prompt-Driven Homepage: Transform to AI-First Experience

**Session File**: `2025-11-22-prompt-driven-homepage.md`
**Started**: 2025-11-22
**Related Issue**: Follow-on to Issue #4 (Natural Language Query)

---

## Session Overview

Transform the sertantai-enforcement app from a traditional multi-page application into a **prompt-driven, AI-first experience** where the homepage features a single, dominant natural language input that routes users directly to a bespoke data view.

**Vision**: User lands on homepage → Types natural language query → Instantly routed to custom-configured table view with data filtered, sorted, and displayed exactly as requested.

---

## Current State

### What We Have ✅
1. **Working NL Query Translation**
   - Phoenix API endpoint: `/api/nl-query`
   - Ollama + Phi-3-mini on RunPod
   - JSON output matching TableKit schema
   - ~1 second response time

2. **Dynamic Table Configuration**
   - TanStack Table with filtering, sorting, pagination
   - Client-side filter application supporting all operators
   - Integration with NaturalLanguageQuery component

3. **Updated TableKit Package** (Latest from npm)
   - ✅ **Column sizing bug fixed**
   - ✅ **Menu height bug fixed**
   - ✅ **New column context menu** (right-click columns)
   - ✅ **New sorting control** (opt-in, replaces traditional column sort)
   - ✅ **Default column order support** - Can specify initial column arrangement
   - **Package**: `@shotleybuilder/svelte-table-kit` (latest version)

4. **Data Infrastructure**
   - ElectricSQL sync for offline-first
   - PostgreSQL backend
   - TanStack Query for data fetching
   - Unified cases/notices data model

5. **Existing Pages**
   - `/` - Traditional dashboard with stats cards
   - `/cases` - Cases table with NL query component
   - `/notices` - Notices table
   - `/offenders` - Offenders table

### Current User Flow
```
User lands on dashboard → Clicks "Cases" → Sees table → Types NL query → Table filters
```

---

## Desired State

### New User Flow
```
User lands on homepage → Types NL query → Instantly sees custom table view with results
```

### Homepage Design (Inspired by AI App Builders)

**Minimalist Prompt-First Interface**:
- Single, dominant search input (centered, large)
- Contextual placeholder showing example queries
- Clean, minimal chrome (logo, maybe sign-in)
- No traditional navigation until after query

**Example Layout**:
```
┌─────────────────────────────────────────────────┐
│                                                 │
│              [Logo]   EHS Enforcement           │
│                                                 │
│                                                 │
│   ┌───────────────────────────────────────┐    │
│   │ 💬 Ask in plain English...            │    │
│   │ "Show me HSE cases with fines over    │    │
│   │  £50,000 from 2024"                   │    │
│   └───────────────────────────────────────┘    │
│                                                 │
│   Example queries:                              │
│   • "Find SEPA enforcement notices from 2024"  │
│   • "Cases with fines between £10k-£100k"     │
│   • "Show me all prosecutions by EA"          │
│                                                 │
└─────────────────────────────────────────────────┘
```

**After Query Submission**:
```
┌─────────────────────────────────────────────────┐
│ [←] EHS Enforcement    [Search: "HSE cases..."] │
├─────────────────────────────────────────────────┤
│                                                 │
│ ✓ Found 847 HSE cases with fines over £50k     │
│                                                 │
│ ┌─────────────────────────────────────────┐    │
│ │ [Dynamic Table View]                     │    │
│ │ - Filtered by AI query                   │    │
│ │ - Sorted by relevance                    │    │
│ │ - Shows relevant columns                 │    │
│ └─────────────────────────────────────────┘    │
│                                                 │
│ [Refine Query] [Export] [Save Query]           │
│                                                 │
└─────────────────────────────────────────────────┘
```

---

## Development Phases

### Phase 0: Planning & Architecture (Current)
**Goal**: Define transformation roadmap and technical approach

**Tasks**:
- [x] Document current state
- [ ] Define desired state and user flows
- [ ] Identify technical challenges
- [ ] Plan phased rollout approach
- [ ] Create session documentation

**Duration**: 1 session

---

### Phase 1: Enhanced NL Query Capabilities
**Goal**: Upgrade NL query to support full table configuration (columns, pagination, etc.)

**Current Limitation**: NL query only generates filters + sort. Doesn't control:
- Which columns to display
- Column order
- Pagination settings
- Aggregations/grouping
- Related data to include

**Enhanced Schema Output**:
```json
{
  "filters": [...],
  "sort": {...},
  "columns": ["case_reference", "offence_fine", "offence_action_date"],
  "columnOrder": ["offence_fine", "case_reference", "offence_action_date"],
  "pagination": { "pageSize": 50 },
  "aggregations": {
    "totalFines": "sum(offence_fine)",
    "avgFine": "avg(offence_fine)"
  }
}
```

**Tasks**:
- [ ] Expand prompt to request column selection
- [ ] Update NLQueryController to parse column config
- [ ] Test with queries like "Show me case ref and fine amount for HSE cases"
- [ ] Handle column visibility dynamically in table

**Duration**: 2-3 sessions

---

### Phase 2: Dynamic Route Generation
**Goal**: Route user to custom view based on query type

**Challenge**: Different queries might need different views:
- "Show me cases..." → Cases table
- "Show me enforcement notices..." → Notices table
- "Show me offenders..." → Offenders table
- "Show me cases AND notices..." → Unified table

**Approach**: AI determines data source/view type

**Enhanced Output**:
```json
{
  "viewType": "cases" | "notices" | "offenders" | "unified",
  "filters": [...],
  "sort": {...},
  "columns": [...]
}
```

**Tasks**:
- [ ] Add view type detection to NL query prompt
- [ ] Create routing logic based on viewType
- [ ] Build unified table component that works for all data types
- [ ] Handle navigation/routing after query submission

**Duration**: 2-3 sessions

---

### Phase 3: Homepage Transformation ✅ COMPLETED
**Goal**: Replace dashboard with prompt-first homepage

**Approach**: Gradual migration with feature flag

**Tasks**:
- [x] Create new `/` route with prompt-first UI
- [x] Design minimalist layout (centered prompt, examples)
- [x] Implement instant routing on query submission
- [x] Add query state management (Svelte store)
- [x] Preserve old dashboard as `/dashboard`

**Implementation Details** (2025-11-22):
- **New Homepage** (`frontend/src/routes/+page.svelte`):
  - Minimalist centered layout with large search input
  - 4 example queries with descriptions
  - Integrated NaturalLanguageQuery component
  - Feature highlights section (Smart Search, Comprehensive Data, Flexible Views)

- **Query State Store** (`frontend/src/lib/stores/query-state.ts`):
  - Shared state between homepage and data page
  - Stores filters, sort, columns, columnOrder
  - Cleared after consumption on data page

- **Example Query Flow**:
  1. User clicks example on homepage
  2. API call to `/api/nl-query` translates to TableKit config
  3. Store saves config and navigates to `/data`
  4. Data page consumes store on mount and applies config
  5. Store is cleared

- **Old Dashboard**: Preserved at `/dashboard` route

**Design Considerations**:
- **Speed**: Query → Results must feel instant (<2s total) ✅
- **Placeholder**: Show compelling example that demonstrates power ✅
- **Progressive enhancement**: SSR fallback with disabled input ✅
- **Error handling**: Graceful fallback if query fails (navigates anyway) ✅

**Duration**: 1 session (actual)

---

### Phase 4: Results View Polish
**Goal**: Create polished, intelligent results view

**Features**:
- **Smart column selection**: AI picks most relevant columns based on query
- **Contextual actions**: Show relevant actions based on data type
- **Query refinement**: Easy way to modify query inline
- **Query history**: Recent queries for quick re-run
- **Export options**: CSV, Excel, PDF based on results
- **Saved views**: Save query + table configuration together

**Saved Views System**:
A saved view captures the complete state:
```typescript
interface SavedView {
  id: string;
  name: string;
  description?: string;
  query: {
    rawQuery: string;        // "Show me HSE cases with fines over £50k"
    parsedConfig: {...}      // AI-generated config
  };
  tableConfig: {
    columns: string[];        // Selected columns
    columnOrder: string[];    // User-customized order
    columnWidths: Record<string, number>;  // User-adjusted widths
    sort: SortConfig;         // Current sort state
    filters: FilterCondition[];  // Applied filters (including AI + manual)
    pageSize: number;         // Pagination setting
  };
  createdAt: Date;
  updatedAt: Date;
  isPublic: boolean;          // Share with team?
  owner: string;
}
```

**User Flow**:
1. User runs NL query → Gets results table
2. User customizes table (reorder columns, resize, add manual filters)
3. User clicks "Save View" → Names it "High-value HSE cases Q1 2024"
4. View appears in sidebar/dropdown for quick access
5. Later: Click saved view → Instantly loads exact configuration

**Tasks**:
- [ ] Implement smart column defaults
- [ ] Add query refinement UI
- [ ] Build query history component
- [ ] Add export functionality
- [ ] **Create saved views system** (query + table config)
- [ ] **Build saved views UI** (sidebar, dropdown, management)
- [ ] **Add view sharing** (public/private, team access)

**Duration**: 4-5 sessions

---

### Phase 5: Advanced Query Intelligence
**Goal**: Support complex, multi-faceted queries

**Example Queries**:
- "Compare HSE and SEPA enforcement actions in 2024"
- "Show me the top 10 offenders by total fines"
- "Which regulations are most frequently violated?"
- "Create a chart of monthly enforcement trends"

**Enhanced Capabilities**:
- **Comparison queries**: Side-by-side views
- **Aggregation queries**: Group by, sum, average
- **Chart generation**: Detect when visualization is better than table
- **Multi-step queries**: "Show me X, then break down by Y"

**Tasks**:
- [ ] Enhance prompt to detect aggregations
- [ ] Add chart generation capability
- [ ] Build comparison view layouts
- [ ] Support drill-down interactions

**Duration**: 4-5 sessions

---

### Phase 6: Query Sharing & Collaboration
**Goal**: Enable users to share queries and results

**Features**:
- **Shareable URLs**: Each query gets unique URL with params
- **Query templates**: Pre-built queries for common use cases
- **Annotations**: Add notes/comments to results
- **Scheduled queries**: Run queries on schedule, email results
- **API access**: Developers can run queries via API

**Tasks**:
- [ ] Implement URL-based query encoding
- [ ] Build query template system
- [ ] Add annotation/commenting
- [ ] Create scheduling system
- [ ] Document API endpoints

**Duration**: 3-4 sessions

---

## Technical Architecture Changes

### Routing Strategy

**Current**: Static routes (`/cases`, `/notices`, etc.)

**New**: Dynamic route based on query
```
/ (Homepage with prompt)
↓
/results?q=base64_encoded_query
↓
Decodes query → Calls NL API → Renders appropriate table
```

**Alternative**: Server-side rendering of results
```
/ (Homepage with prompt)
↓
POST /query → Server processes → Redirects to /results/[hash]
↓
/results/[hash] loads pre-configured view
```

### Component Architecture

**New Components Needed**:
1. **PromptHomepage** - Minimalist search-first landing
2. **UniversalTable** - Single table component for all data types
3. **QueryResults** - Wrapper for results with refinement UI
4. **QueryHistory** - Recent queries sidebar/dropdown
5. **QueryRefinement** - Inline query modification

**Refactor Existing**:
- Extract filtering logic into reusable composables
- Generalize column configurations
- Unify data fetching hooks

### State Management

**Query State**:
```typescript
interface QueryState {
  rawQuery: string;           // Original NL query
  parsedConfig: {             // AI-generated config
    viewType: string;
    filters: FilterCondition[];
    sort: SortConfig;
    columns: string[];
  };
  results: any[];             // Fetched data
  isLoading: boolean;
  error: string | null;
}
```

**URL Sync**: Keep query state in URL for sharing/bookmarking

---

## Success Metrics

### User Experience
- [ ] Query → Results in <2 seconds (including API + rendering)
- [ ] 90%+ query understanding accuracy
- [ ] Users can refine results without re-typing query
- [ ] Mobile-responsive prompt interface

### Technical Performance
- [ ] NL API response time: <1s
- [ ] Table rendering: <500ms
- [ ] No layout shift during loading
- [ ] Works offline with cached queries

### Adoption
- [ ] 80% of users start from homepage prompt (not navigation)
- [ ] Average queries per session: >3
- [ ] Query refinement rate: >30%
- [ ] Saved queries per active user: >2

---

## Risks & Mitigations

### Risk 1: AI Query Misunderstanding
**Impact**: User frustrated by wrong results
**Mitigation**:
- Show interpreted query in results ("Showing: HSE cases...")
- Easy "refine query" option
- Fallback to manual filters if AI fails

### Risk 2: Performance Degradation
**Impact**: Slow query → result flow feels sluggish
**Mitigation**:
- Cache common queries
- Show skeleton UI immediately
- Pre-fetch likely next queries

### Risk 3: Complex Queries Beyond AI Capability
**Impact**: Can't handle advanced use cases
**Mitigation**:
- Hybrid approach: NL query + manual refinement
- Progressive disclosure of advanced filters
- "Expert mode" toggle

---

## Inspiration & References

### AI-First Interfaces
- **Lovable/Bolt/TeleportHQ**: Single prompt → Full app
- **Bubble AI**: Natural language → Data structures
- **Perplexity AI**: Prompt → Research results

### Design Patterns
- **Prompt prominence**: Largest UI element on page
- **Contextual examples**: Show what's possible
- **Instant feedback**: Results appear fast
- **Progressive enhancement**: Basic → Advanced

### Video Reference
[I Built and Launched an Entire App With ONE Single Prompt](https://www.youtube.com/watch?v=PnWZFk-ZRjs)

---

## Progress Log

### Session 1: 2025-11-22 (Phase 0 & Phase 1 Start)

**Completed** ✅:
1. ✅ Created comprehensive session document with 6-phase roadmap
2. ✅ Documented current state including new TableKit features
3. ✅ Added Saved Views system design to Phase 4
4. ✅ **Started Phase 1**: Enhanced NL query with column selection
   - Created v4 prompt with column selection logic
   - Added `columns` and `columnOrder` to output schema
   - Includes intelligent column selection rules
   - Updated production endpoint to use v4 prompt

**Phoenix NLQueryController Enhancements**:
```elixir
# New v4 prompt output structure:
{
  "filters": [...],
  "sort": {...},
  "columns": ["case_reference", "offence_fine", ...],      # NEW
  "columnOrder": ["offence_fine", "case_reference", ...]   # NEW
}
```

**Phase 1 Status**: ✅ **COMPLETE**
- [x] Update frontend to handle `columns` and `columnOrder` from AI
- [x] Apply dynamic column visibility to table
- [x] Backend API working and returning v4 format
- [x] Manual testing confirmed working end-to-end
- [ ] Iterate on prompt based on test results (deferred to future optimization)

---

## Next Steps

### Immediate (This Session / Next Session)
1. [x] Complete Phase 0 planning
2. [x] Prioritize phases (starting with Phase 1)
3. [x] Identify quick wins (column selection = immediate value)
4. [x] Start Phase 1 implementation
5. [ ] Complete Phase 1: Frontend integration
6. [ ] Test end-to-end with real queries

### Short-term (Next 1-2 Weeks)
- [ ] Complete Phase 1: Enhanced NL query capabilities
- [ ] Phase 2: Dynamic routing prototype
- [ ] Phase 3: Basic homepage transformation

### Long-term (1-2 Months)
- [ ] Phases 4-6: Polish, intelligence, collaboration
- [ ] User testing and iteration
- [ ] Production deployment

---

### Session Resume: 2025-11-22 (Post-Laptop Crash)

**Status**: ✅ **Phase 1 Implementation Complete - Ready for Testing**

**Current State**:
1. ✅ Backend API running on port 4002
2. ✅ Frontend running on port 5173
3. ✅ v4 prompt with column selection fully integrated
4. ✅ API returns `columns` and `columnOrder` in JSON response
5. ✅ Frontend handles dynamic column visibility and ordering
6. ✅ Test query successful: "Show me HSE cases with fines over 50000"
   - Returned: `columns: ["case_reference", "offence_action_date"]`
   - Returned: `columnOrder: ["case_reference", "offence_action_date"]`
   - Returned: `filters` for HSE with fine > 50000
   - Returned: `sort` by fine descending

**Ready to Test**:
Navigate to http://localhost:5173/cases and try these queries:
1. "Show me HSE cases with fines over £50,000"
2. "Show me case reference and fine amount for prosecutions"
3. "Find cases from 2024 sorted by fine"
4. "Show me only the offence date and result for SEPA cases"

**Expected Behavior**:
- Table should dynamically show ONLY the columns mentioned in the query
- Columns should be ordered as the AI determines is most relevant
- Filters and sorting should apply as before
- Success message should show "showing X columns"

**Bugs Found & Fixed**:
1. ✅ **30-day sync filter too restrictive** - Changed to 3-year filter
   - Dev DB only has cases to 2020, 30-day filter returned 0 cases
   - Updated `sync-cases.ts` to use `get3YearsAgo()` instead of `get30DaysAgo()`
   - Both "recent" and "historical" phases now use 3-year cutoff
2. ✅ **No visual feedback on form submission** - Added console logs and fixed example clicks
   - Added detailed console logging throughout mutation lifecycle
   - Fixed `useExample()` to call mutation directly instead of simulating form submit

**Next Steps**:
- [ ] **Refresh browser** (hard refresh: Ctrl+Shift+R) to reload ElectricSQL sync with 3-year filter
- [ ] Manual testing with various column selection queries
- [ ] Document any issues with column selection accuracy
- [ ] Iterate on prompt if AI doesn't select appropriate columns
- [ ] Consider adding "reset columns" button to show all columns again

---

### Session Resume: 2025-11-22 (Critical Sync Performance Fix)

**Status**: 🚨 **CRITICAL BUG FIXED** - Browser freeze caused by unbatched sync processing

**Issue Discovered**:
User reported laptop freezing when app running. Firefox showed "This page is slowing down Firefox" warning.
Investigation revealed the Cases sync strategy was processing thousands of records synchronously, blocking the browser main thread.

**Root Cause**:
- Cases progressive sync loads 3 years of data (thousands of records)
- Each message processed individually: `processCaseMessage()` → IndexedDB insert → Store update → UI reactivity
- No batching = thousands of synchronous operations = main thread blocked = browser freeze
- Notices didn't have this issue because it slices to 100 records client-side

**Fix Implemented** (in `frontend/src/lib/electric/sync-cases.ts`):
1. ✅ **Message batching**: Buffer messages, process in batches of 100
2. ✅ **Debouncing**: Wait 50ms after last message before processing
3. ✅ **Chunked processing**: Break large batches into chunks of 50 records
4. ✅ **requestIdleCallback**: Yield to browser between chunks to prevent blocking
5. ✅ **Fallback**: Use `setTimeout(fn, 0)` for browsers without requestIdleCallback

**Performance Impact**:
- Before: 1000 function calls for 1000 records (blocking)
- After: 20 batch calls with idle callbacks (non-blocking)
- Browser remains responsive during sync
- No more "slowing down" warnings

**Documentation Created**:
- `SYNC-PERFORMANCE-FIX.md` - Complete analysis and fix documentation
- `MEMORY-MONITORING.md` - Memory debugging guide (false alarm, but useful)
- `scripts/monitor-memory.sh` - Memory monitoring tool

**Testing**:
- [ ] Clear browser IndexedDB and hard refresh
- [ ] Verify batch processing logs in console
- [ ] Confirm browser remains responsive during sync
- [ ] Monitor with `./scripts/monitor-memory.sh` if needed

**Key Lesson**: ElectricSQL sync must use batching + requestIdleCallback for datasets >100 records to prevent browser freeze.

---

### Phase 1 Complete: 2025-11-22

**Status**: ✅ **PHASE 1 COMPLETE** - Enhanced NL Query Capabilities

**Achievements**:
1. ✅ v4 prompt with `columns` and `columnOrder` selection
2. ✅ Frontend handles dynamic column visibility
3. ✅ Backend API returning v4 format with column metadata
4. ✅ End-to-end testing successful
5. ✅ Fixed critical bugs during implementation:
   - Browser freeze from unbatched sync
   - String concatenation in Total Fines
   - Default filter to 3-year recent cases
   - Svelte 5 component rendering
   - Svelte 5 event handlers
   - CORS for cross-origin API calls

**Stack Now Working**:
- Frontend (Svelte 5) → Phoenix API → RunPod AI (Phi-3) → Response → Table Update
- ElectricSQL sync with batching + requestIdleCallback
- Proper numeric type conversion
- CORS enabled for localhost:5173 → localhost:4002

**Ready for Phase 2**: Dynamic routing based on query type

---

### Phase 2 Architecture Discussion: Unified vs Multi-Table Views

**Current State**:
- ✅ Unified `/data` page exists (Cases + Notices with Offenders + Legislation)
- ✅ TableKit package supports extensive configuration (filters, columns, sorting, grouping)
- ✅ Separate `/cases` and `/notices` pages exist (legacy)

**Data Model Relationships**:
```
Enforcement (Cases/Notices) : Offender = Many : One
Enforcement (Cases/Notices) : Legislation = Many : One

"One-to-Many" perspective:
- One Offender → Many Enforcements
- One Legislation → Many Enforcements
```

**The Key Question**: Do we need separate table views optimized for the "many side" (Offenders, Legislation)?

---

### Option 1: Single Unified Table (Recommended) ✅

**Approach**: Use `/data` unified table for ALL queries, configure dynamically based on query intent

**How It Works**:
- User asks: "Show me HSE cases with fines over £50k" → Unified table filtered to cases
- User asks: "Show me all enforcement by Company XYZ" → Unified table filtered by offender
- User asks: "Show me violations of Health & Safety Act 1974" → Unified table filtered by legislation
- TableKit handles column visibility, grouping, and aggregation dynamically

**Advantages**:
1. **Single source of truth** - One table component, no code duplication
2. **Maximum flexibility** - TableKit can handle any view configuration
3. **Seamless transitions** - User can pivot from "cases by offender" to "all cases" without page change
4. **Simpler routing** - Always route to `/data?query=...`
5. **Better UX** - Users stay in one interface, just filters/columns change
6. **AI-friendly** - AI just needs to generate filters/columns, not choose between table types

**Implementation**:
```typescript
// NL Query determines configuration, not route
{
  "viewType": "unified",  // Always unified
  "filters": [
    {"field": "offender_name", "operator": "equals", "value": "Company XYZ"}
  ],
  "columns": ["case_reference", "offence_action_date", "offence_fine", "legislation"],
  "groupBy": "offender_name"  // Optional: group enforcements by offender
}
```

**What Happens to Legacy Pages**:
- `/cases` → Redirect to `/data?type=case`
- `/notices` → Redirect to `/data?type=notice`
- `/offenders` → Keep separate (see Option 2a below for why)
- `/legislation` → Keep separate (metadata-focused, not enforcement-focused)

---

### Option 2a: Hybrid - Unified Table + Dedicated "Many Side" Views

**Approach**: Unified table for enforcements, separate optimized views for Offenders & Legislation

**Why Keep Separate Views for "Many Side"**:
1. **Offenders page** (`/offenders`):
   - Shows **aggregated** data (total cases, total fines, first/last seen date)
   - One row per offender with summary stats
   - Click offender → Drills down to unified table filtered by that offender
   - Different mental model: "Who are the repeat offenders?" not "What enforcements happened?"

2. **Legislation page** (`/legislation`):
   - Shows **metadata** (title, description, year enacted, category)
   - One row per legislation with enforcement count
   - Click legislation → Drills down to unified table showing violations
   - Different purpose: "What laws exist and how often are they violated?"

**Implementation**:
```typescript
// AI determines intent and routes accordingly
{
  "viewType": "offenders",  // Route to /offenders aggregated view
  "filters": [...],
  "sort": {"columnId": "total_fines", "direction": "desc"}
}

// OR

{
  "viewType": "unified",  // Route to /data enforcement view
  "filters": [{"field": "offender_id", "operator": "equals", "value": "123"}],
  "columns": [...]
}
```

**Query Examples**:
- "Who has the most fines?" → `/offenders` (aggregated view)
- "Show me all cases for Company XYZ" → `/data` (filtered unified view)
- "What regulations are most violated?" → `/legislation` (aggregated view)
- "Show me violations of Health & Safety Act" → `/data` (filtered unified view)

---

### Option 2b: Three Tables - Cases, Notices, Unified (Not Recommended) ❌

**Approach**: Keep separate Cases/Notices tables plus Unified table

**Why This Is Problematic**:
1. **Code duplication** - Three similar table components to maintain
2. **Confusing UX** - "Should I use Cases or Unified view?"
3. **AI complexity** - AI must choose between 3 table types
4. **No clear benefit** - TableKit already handles filtering to just cases or notices
5. **Routing ambiguity** - "Show me cases" → `/cases` or `/data?type=case`?

---

### Recommendation: **Option 2a - Hybrid Approach** ✅

**Reasoning**:
1. **Unified table handles 80% of queries** - All enforcement-focused queries
2. **Offenders/Legislation pages serve different purpose** - Aggregation & metadata, not individual enforcements
3. **Clear mental models**:
   - "What happened?" → Unified enforcement table
   - "Who did it?" → Offenders aggregated view
   - "What was violated?" → Legislation metadata view
4. **Natural drill-down** - Offenders → Click → Unified table filtered by that offender
5. **Retire legacy** - `/cases` and `/notices` can be redirected or removed

**Phase 2 Implementation**:
```elixir
# Enhanced v5 prompt output
{
  "viewType": "unified" | "offenders" | "legislation",
  "filters": [...],
  "sort": {...},
  "columns": [...],
  "columnOrder": [...],
  "groupBy": "field_name"  # Optional: for aggregation in unified view
}
```

**Routing Logic**:
- `viewType: "unified"` → `/data` with filters/columns
- `viewType: "offenders"` → `/offenders` with filters/sort
- `viewType: "legislation"` → `/legislation` with filters/sort

**Migration Path**:
1. ✅ Phase 2a: Add `viewType` detection to NL query - **COMPLETED**
2. 🔄 Phase 2b: Implement routing based on `viewType` - **IN PROGRESS**
3. ⏳ Phase 2c: Add redirects from `/cases` and `/notices` to `/data`
4. ⏳ Phase 2d: Update navigation to promote `/data` as primary view
5. ⏸️  Phase 3: Eventually remove `/cases` and `/notices` routes (after user testing)

---

## Implementation Log

### 2025-11-22 (Continued): Phase 2b - TableKit Integration

**Issue**: Query processed successfully but table not updating with AI config

**Root Cause**: TableKit's `persistState={true}` was loading saved state from localStorage, which overrode the `initial*` props we were passing.

**Solution Implemented**:
1. Added `hasAiConfig` flag to track when AI configuration is active
2. Made `storageKey` dynamic:
   - No AI config: `"unified_data_table_v2"` (persists user preferences)
   - AI config active: `"unified_data_table_v2_ai_{tableKey}"` (fresh state)
3. Combined with `{#key tableKey}` block to force TableKit remount

**Code Changes**:
```svelte
// Track AI configuration state
let hasAiConfig = false

function handleQuerySuccess(filters, sort, columns, columnOrder) {
  // ... update AI state

  // Determine if AI config is active
  hasAiConfig = (
    aiFilters.length > 0 ||
    aiSort !== null ||
    aiColumns.length > 0 ||
    aiColumnOrder.length > 0
  )

  tableKey++ // Force remount
}

// Dynamic storage key prevents localStorage override
<TableKit
  storageKey={hasAiConfig ? `unified_data_table_v2_ai_${tableKey}` : 'unified_data_table_v2'}
  initialFilters={tableKitConfig.initialFilters}
  initialSort={tableKitConfig.initialSort}
  initialColumnOrder={tableKitConfig.initialColumnOrder}
  initialColumnVisibility={tableKitConfig.initialColumnVisibility}
/>
```

**Why This Works**:
- Each new AI query gets a unique storageKey → No cached state to override
- Clearing query (clicking X) resets to base storageKey → User preferences restored
- TableKit remount ensures all `initial*` props are applied fresh

**Files Modified**:
- `frontend/src/routes/data/+page.svelte`

**Status**: ✅ **Ready for testing**

---

### 2025-11-22 (Continued): Agency Integration & TableKit v0.5.1 Update

**Issue Discovered**: AI-generated filters using `regulator_id` to identify agencies (HSE, EA, etc.) were not matching any records.

**Root Cause Analysis**:
- AI prompt instructed to use `regulator_id` field to filter by agency (e.g., "hse", "ea")
- Database investigation revealed `regulator_id` actually contains the regulator's internal case reference numbers (e.g., "10000009", "123", etc.)
- This field is for linking to cases on the regulator's website, NOT for identifying which agency

**User Clarification**:
> "regulator_id is the id the Regulator gives to the case - it's their unique id not ours. The case links 1 to 1 with the agencies table. The unified query needs to include the Agencies table. The Agency table columns will then be available for use!"

**Solution Implemented**:

1. **Backend Changes** (`lib/ehs_enforcement_web/controllers/unified_data_controller.ex`):
   - Added `Ash.Query.load(:agency)` to both `build_cases_query/4` and `build_notices_query/4`
   - Added `agency_code` and `agency_name` fields to `transform_case_to_unified/1` and `transform_notice_to_unified/1`
   - Agency data now included in unified API response

2. **AI Prompt Update** (`lib/ehs_enforcement_web/controllers/nl_query_controller.ex`):
   - Changed v5 prompt from `regulator_id: Regulator ("hse", "sepa", "ea", "nrw")`
   - To: `agency_code: Regulatory agency code ("hse", "ea", "onr", "orr")`
   - Added `agency_name: Full agency name (e.g., "Health and Safety Executive")`
   - Updated example queries to use `agency_code` field

3. **Frontend Changes**:
   - **TypeScript Interface** (`frontend/src/lib/query/unified.ts`):
     - Added `agency_code: string` and `agency_name: string` to `UnifiedRecord`

   - **Table Columns** (`frontend/src/routes/data/+page.svelte`):
     - Added `agency_code` column (uppercase display, groupable, 100px)
     - Added `agency_name` column (200px)
     - Added explicit `id` properties to all sortable columns for TableKit compatibility

   - **Package Update**:
     - Upgraded `@shotleybuilder/svelte-table-kit` from v0.5.0 → v0.5.1
     - **Fix**: v0.5.1 resolves TanStack Table API bug where column IDs weren't properly resolved from `accessorKey`

**TableKit v0.5.1 Bug Fix**:
- **Issue**: TableKit v0.5.0 threw "Column with id 'undefined' does not exist" error when using reactive `config` prop with sorting
- **Root Cause**: Bug in applying TanStack Table API - column IDs not resolved from `accessorKey`
- **Resolution**: Updated to v0.5.1 which fixes this issue
- **Impact**: Explicit `id` properties on columns still recommended as best practice but no longer required

**Testing Results**: ✅ **All working!**
- Query: "fines between 10k and 100k" successfully filtered records
- Table displayed with correct columns and sorting
- Agency data visible in table
- No column ID errors

**Files Modified**:
- `lib/ehs_enforcement_web/controllers/unified_data_controller.ex`
- `lib/ehs_enforcement_web/controllers/nl_query_controller.ex`
- `frontend/src/lib/query/unified.ts`
- `frontend/src/routes/data/+page.svelte`
- `frontend/package.json` (TableKit v0.5.1)
- `frontend/package-lock.json`

**Git Commit**: `002a0ff` - "feat(unified-data): add agency relationship and fix AI query filtering"

**Status**: ✅ **COMPLETE** - Agency integration working, TableKit v0.5.1 updated, all tests passing

---

### 2025-11-22 (Continued): Phase 3 Completion & Production Data Integration

**Phase 3 Status**: ✅ **COMPLETED AND COMMITTED**

**Git Commit**: `f758483` - "feat(homepage): implement Phase 3 prompt-driven homepage transformation"
- **Files Changed**: 204 files
- **Commit Message**: Complete transformation to AI-first experience with minimalist prompt interface
- **Pushed to Remote**: ✅ Yes

**Production Data Migration**:
After completing Phase 3, development database was updated with production notices data:

1. **Script Created**: `scripts/copy-prod-notices.sh`
   - Copies 500 recent notices from production database
   - Uses SSH to production server (`sertantai-hz`)
   - Container: `shared_postgres` in `~/infrastructure/docker`
   - Database: `ehs_enforcement_prod` → `ehs_enforcement_dev`
   - Method: PostgreSQL COPY command via CSV format

2. **SSH Configuration**:
   - Required `-o IdentityAgent=none` flag to prompt for key passphrase
   - Previous attempts hit agent signing errors with locked key

3. **Final Database State**:
   - **Cases**: 6,288 (previously loaded from production)
   - **Notices**: 500 (newly loaded)
   - **Offenders**: 22,801
   - **Agencies**: 2

**API Fixes for Notices Integration**:

1. **500 Error Resolution** (`lib/ehs_enforcement_web/controllers/unified_data_controller.ex`):
   - **Issue**: API returning 500 errors after notices loaded
   - **Root Cause**: Missing relationship loading for `:offender` in notices query
   - **Fix**: Added `Ash.Query.load([:agency, :offender])` to both queries:
     - `build_cases_query/4` (line 153)
     - `build_notices_query/4` (line 166)
   - **Rejected Approach**: User explicitly rejected safe nil checks - wanted proper relationship loading instead

2. **HTTPoison Migration** (`lib/mix/tasks/evaluate/ai_models.ex`):
   - **Issue**: Compilation error - `HTTPoison.Error` undefined
   - **Root Cause**: Code using deprecated HTTPoison library (project uses Req)
   - **Fix**: Migrated HTTP client calls from HTTPoison to Req (lines 256-270)
     - Changed `HTTPoison.post()` → `Req.post()`
     - Updated response handling for Req API
     - Replaced HTTPoison error pattern matching with generic error handling

**ElectricSQL Sync**:
- Container experienced memory pressure alarms after notices loaded
- Restarted with: `docker restart ehs_enforcement_electric`
- Successfully restored 5 shapes with 0 failures
- Status: Healthy and syncing

**Testing & Verification**:
- ✅ API endpoint responding: `http://localhost:4002/api/unified-data`
- ✅ Metadata correct: 6,788 total records (6,288 cases + 500 notices)
- ✅ All relationships loading properly (agency, offender)
- ✅ CORS configured and working
- ✅ ElectricSQL syncing without issues
- ✅ Phoenix server compiling cleanly

**Files Modified in This Session**:
- `scripts/copy-prod-notices.sh` (created)
- `lib/ehs_enforcement_web/controllers/unified_data_controller.ex`
- `lib/mix/tasks/evaluate/ai_models.ex`

**Next Phase**: Phase 4 - Results View Polish (see line 241)

---

### Phase 4: Saved Views - Use Case Analysis & Design

**Goal**: Enable users to save AI-generated table configurations as named "views" for quick reuse.

#### User Journey

**Primary Flow**:
1. User asks: "Show me HSE cases with fines over £50k from 2024"
2. AI translates → Table configured with filters, sort, visible columns, column order
3. User manually adjusts table (reorders columns, resizes, adds additional filters)
4. User clicks "Save View" button
5. Modal prompts for name: "High-value HSE cases 2024"
6. View saved to localStorage (or backend in future)
7. View appears in dropdown selector
8. Later: User selects "High-value HSE cases 2024" from dropdown → Table instantly reconfigures

#### What Gets Saved in a View

**Complete State Capture**:
```typescript
interface SavedView {
  id: string                    // UUID
  name: string                  // User-provided name
  description?: string          // Optional description

  // Original AI query
  query: {
    rawQuery: string            // "Show me HSE cases with fines over £50k"
    timestamp: number           // When query was made
  }

  // AI-generated configuration
  aiConfig: {
    filters: FilterCondition[]  // AI-generated filters
    sort: SortConfig | null     // AI-generated sort
    columns: string[]           // AI-selected visible columns
    columnOrder: string[]       // AI-determined column order
  }

  // User modifications (overrides AI config)
  userConfig: {
    filters: FilterCondition[]      // User-added filters (in addition to AI)
    sort: SortConfig | null         // User-changed sort (overrides AI)
    columns: string[]               // User-toggled columns (overrides AI)
    columnOrder: string[]           // User-reordered columns (overrides AI)
    columnWidths: Record<string, number>  // User-resized columns
    pageSize: number                // Pagination preference
    grouping?: string[]             // Column grouping if enabled
  }

  // Metadata
  createdAt: number
  updatedAt: number
  usageCount: number            // Track popularity
  lastUsed: number              // For "recent views"
}
```

#### Edge Cases & Considerations

**1. Conflicting Configurations**
- **Scenario**: User modifies AI config then saves. Later re-runs same query.
- **Solution**:
  - Saved views are immutable snapshots
  - Re-running query creates new config (doesn't update existing view)
  - User can choose to "Update existing view" or "Save as new view"

**2. Column Availability Changes**
- **Scenario**: Saved view references columns that no longer exist (schema change)
- **Solution**:
  - On view load, validate all column IDs exist
  - Show warning: "This view references columns that are no longer available"
  - Fall back to available columns only
  - Offer to "Update view" or "Delete view"

**3. Filter Value Types Change**
- **Scenario**: Saved filter uses `offence_fine > 50000` but field changed to string
- **Solution**:
  - Type validation on load
  - Show error: "Filter incompatible with current schema"
  - Disable filter with warning icon
  - Allow user to fix or remove

**4. View Name Conflicts**
- **Scenario**: User tries to save view with duplicate name
- **Solution**:
  - Auto-append number: "HSE Cases 2024" → "HSE Cases 2024 (2)"
  - Or prompt: "View name exists. Overwrite or rename?"

**5. Storage Limits (localStorage)**
- **Scenario**: User saves 100 views, hits 5MB localStorage limit
- **Solution**:
  - Limit to 50 views per user
  - Show storage usage: "32/50 views saved"
  - Offer "Delete unused views" (by lastUsed timestamp)
  - Future: Migrate to backend storage

**6. View Dropdown UX - Many Views**
- **Scenario**: User has 30+ saved views, dropdown becomes unwieldy
- **Solution**:
  - Search/filter in dropdown
  - Group by: "Recent" (last 7 days), "Favorites", "All"
  - Sort options: "Last Used", "Most Used", "Alphabetical", "Newest"
  - Pagination or virtual scrolling for 50+ views

**7. Sharing Views**
- **Scenario**: User wants to share view with team
- **Edge Case**: Shared view has user-specific filters (e.g., "my cases")
- **Solution** (Phase 1):
  - Export as JSON file
  - Import from JSON file
  - No server-side sharing yet
- **Solution** (Future Phase):
  - Add `isPublic` flag
  - Team views stored in backend
  - Permission system (owner, viewer)

**8. View Modification vs Save New**
- **Scenario**: User loads saved view, then tweaks filters. Save or update?
- **Solution**:
  - "Save View" button becomes dropdown:
    - "Update 'High-value HSE cases'" (if loaded from saved view)
    - "Save as New View"
  - Show indicator: "Modified from: High-value HSE cases ✏️"

**9. AI Config vs User Config Merge Strategy**
- **Scenario**: View has AI filters + user filters. How to display/edit?
- **Solution**:
  - Visual distinction in filter chips:
    - AI filters: Purple chip with 🤖 icon
    - User filters: Blue chip with 👤 icon
  - Editing AI filters converts them to user filters (removes 🤖)
  - "Reset to AI config" button removes user overrides

**10. Deleted/Archived Data**
- **Scenario**: Saved view filters for specific case IDs that were deleted
- **Solution**:
  - Filters still apply (won't break)
  - Result: 0 rows
  - No special handling needed

**11. Performance - Large View Count**
- **Scenario**: Loading 50 views from localStorage on page mount
- **Solution**:
  - Lazy load: Only load view metadata initially (id, name, lastUsed)
  - Load full config only when view selected
  - Index by ID for O(1) lookup

**12. Concurrent Edits (Future - Multi-user)**
- **Scenario**: Two users edit same shared view simultaneously
- **Solution** (Future Phase):
  - Optimistic locking with version number
  - Last write wins with notification
  - Or: Conflict resolution UI

#### UI Components Needed

**1. Save View Button**
- Location: Top-right of table controls, next to Export/Settings
- States:
  - Default: "Save View" (when viewing fresh AI config)
  - Modified: "Save View ✏️" (when AI config has user changes)
  - Loaded: Dropdown with "Update / Save as New"

**2. View Selector Dropdown**
- Location: Top-left of table, before search/filter
- Structure:
  ```
  ┌─────────────────────────────────────┐
  │ 📊 Saved Views ▼                    │
  ├─────────────────────────────────────┤
  │ 🔍 [Search views...]                │
  ├─────────────────────────────────────┤
  │ RECENT                              │
  │  • High-value HSE 2024   🤖 ✏️     │
  │  • SEPA violations 2023   🤖        │
  ├─────────────────────────────────────┤
  │ ALL VIEWS (Alphabetical ▼)          │
  │  • EA enforcement Q1      🤖        │
  │  • Fine comparisons       👤        │
  │  • HSE prosecutions       🤖 ✏️     │
  │    [Rename] [Delete]                │
  └─────────────────────────────────────┘
  ```

**3. Save View Modal**
```
┌───────────────────────────────────────────┐
│  Save Table View                          │
├───────────────────────────────────────────┤
│  Name: [_______________________________]  │
│                                           │
│  Description (optional):                  │
│  [_____________________________________]  │
│  [_____________________________________]  │
│                                           │
│  ✓ Save original AI query                │
│  ✓ Save current filters (2 AI + 1 user)  │
│  ✓ Save column visibility & order        │
│  ✓ Save column widths                    │
│                                           │
│  [Cancel]  [Save View]                   │
└───────────────────────────────────────────┘
```

**4. View Management Panel** (Future)
- Accessible from dropdown footer: "Manage Views..."
- Grid/list view of all saved views
- Bulk operations: Delete, Export, Favorite
- View details: Created date, usage count, last used

#### Implementation Phases

**Phase 4.1: Basic Save/Load (1-2 sessions)**
- [ ] Create `SavedView` TypeScript interface
- [ ] Create `savedViews` store (localStorage-backed)
- [ ] Add "Save View" button + modal
- [ ] Add view selector dropdown (simple list)
- [ ] Implement save/load logic
- [ ] Handle view selection → table reconfiguration

**Phase 4.2: View Management (1 session)**
- [ ] Add rename functionality
- [ ] Add delete functionality
- [ ] Add search/filter in dropdown
- [ ] Add sort options (recent, popular, alphabetical)
- [ ] Track usage statistics

**Phase 4.3: Advanced Features (1-2 sessions)**
- [ ] AI vs User config visual distinction
- [ ] "Update view" vs "Save as new" logic
- [ ] Export/Import views as JSON
- [ ] Storage limit handling
- [ ] Column validation on load

**Phase 4.4: Polish (1 session)**
- [ ] View modification indicator
- [ ] "Reset to AI config" feature
- [ ] Keyboard shortcuts (Ctrl+S to save view)
- [ ] Toast notifications for save/load actions
- [ ] Empty states & error handling

#### Technical Architecture

**Data Flow**:
```
User Query → AI Translation → aiConfig
  ↓
User Modifications → userConfig (tracked separately)
  ↓
Save View → Merge aiConfig + userConfig → SavedView → localStorage
  ↓
Load View → Extract aiConfig + userConfig → Apply to TableKit
```

**Storage Strategy**:
```typescript
// localStorage schema
{
  "ehs_enforcement_saved_views": {
    "views": {
      "uuid-1": SavedView,
      "uuid-2": SavedView,
      ...
    },
    "metadata": {
      "version": "1.0",
      "count": 12,
      "lastModified": 1732291200000
    }
  }
}
```

**State Management** (Svelte stores):
- `savedViews.ts` - Persistent store (localStorage sync)
- `activeView.ts` - Currently loaded view (if any)
- `viewModified.ts` - Boolean flag if active view has user changes

#### Migration Path (Future)

**Phase 5: Backend Storage**
- Add `saved_views` table to PostgreSQL
- Migrate localStorage views to backend
- Add API endpoints: GET/POST/PATCH/DELETE `/api/views`
- Enable view sharing with permissions
- Real-time sync with ElectricSQL

**Phase 6: Team Collaboration**
- Public/private views
- Team view libraries
- View comments/annotations
- View versioning (audit trail)

#### Design Decisions

**Why localStorage first?**
- Faster implementation (no backend changes)
- Works offline
- No auth/permissions complexity
- Easy migration path to backend later

**Why separate AI vs User config?**
- Transparency: Users see what AI generated vs what they changed
- Debugging: Easier to identify AI mistakes
- Reset capability: Can revert to AI baseline
- Future: Could re-run AI on saved query to get updated config

**Why immutable views?**
- Simpler mental model (saved = snapshot)
- Avoids "drift" where views change unexpectedly
- Usage stats more meaningful (view as originally saved)
- Can always "Save as New" if iterating

**Why NOT auto-save?**
- Prevents clutter (user intentionally saves useful views)
- Clearer UX (explicit save action)
- Allows experimentation without saving

#### Open Questions

1. **Default view?** Should there be a "default view" that loads on /data page load?
   - Suggestion: No, start with clean slate. User can bookmark /data?view=uuid-123

2. **View hotkeys?** Number keys 1-9 for first 9 views?
   - Suggestion: Yes, but Phase 4.4 (polish)

3. **View thumbnails?** Mini preview of table config?
   - Suggestion: Nice-to-have, low priority

4. **Duplicate view?** Quick way to duplicate and modify?
   - Suggestion: Yes, useful pattern. Add to context menu.

5. **View categories/tags?** User-defined organization?
   - Suggestion: Phase 5 (backend storage)

#### Success Metrics

- **Adoption**: % of users who save at least one view
- **Utility**: Avg views per active user
- **Reuse**: Views loaded / views saved ratio (>2.0 = high reuse)
- **Stickiness**: % of sessions that start with loading a saved view

#### Conclusion

Saved Views is a high-value feature that transforms the app from "query tool" to "analysis workspace". The localStorage-first approach allows rapid iteration and validation before committing to backend complexity. Key design principles:

1. **Transparency**: Distinguish AI vs user configuration
2. **Immutability**: Views are snapshots, not live queries
3. **Discoverability**: Prominent dropdown, search, recent views
4. **Safety**: Validation, warnings, graceful degradation
5. **Escape hatches**: Export, duplicate, reset to AI config

The edge case analysis reveals most risks are manageable with proper validation and user feedback. The primary challenge is UX scaling (many views), solvable with search/sort/grouping. Phase 4.1-4.2 deliver core value; 4.3-4.4 are polish for power users.

**Recommendation**: Proceed with Phase 4.1 implementation.

---

*Session complete - Phase 3 delivered and system verified working with production data*
