---
session: Agency CRUD - Local-First Implementation
status: closed
opened: 2025-11-16
closed: 2025-11-16
outcome: success
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Agency CRUD - Local-First Implementation

**Session File**: `2025-11-16-agency-crud-local-first.md`

## Session Overview

**Started**: 2025-11-16 11:59 UTC
**Status**: ✅ PHASES 1-4 COMPLETE - Mutations with optimistic updates working!
**Current Phase**: Ready for Phase 5 - Full CRUD (Edit/Update/Delete)
**GitHub Issue**: https://github.com/shotleybuilder/sertantai-enforcement/issues/1

## Context

First feature implementation using the new local-first TanStack stack. Building Agency CRUD to:
1. Validate the complete architecture works end-to-end
2. Establish patterns for offenders/notices/cases
3. Test real-time sync from PostgreSQL → ElectricSQL → TanStack DB → UI

**Previous Session**: `2025-11-15-implement-tanstack-db.md` (TanStack stack implementation - COMPLETE)

## Goals

### Primary Objectives
1. ✅ Create GitHub issue for tracking
2. ✅ Seed test agencies in PostgreSQL
3. ✅ Configure ElectricSQL to sync agencies table
4. ✅ Verify agencies appear in frontend automatically
5. ✅ Build agencies list page with TanStack Query
6. ✅ Create agency form with TanStack mutations
7. ✅ Implement optimistic updates for instant UI feedback
8. ✅ Match production LiveView styling
9. ⏳ Test offline-first behavior (Phase 5)

### Success Criteria
- ✅ Can create agencies via frontend form
- ✅ Real-time sync works (changes appear instantly via ElectricSQL)
- ✅ Optimistic mutations with instant UI updates
- ✅ Reference pattern established for other entities
- ✅ Styling matches production Phoenix LiveView app

## Implementation Plan

### Phase 1: Verify Sync Layer ✅ COMPLETE
- [x] Verify agencies table exists in PostgreSQL
- [x] Verify Ash resource has correct actions
- [x] Create GitHub issue
- [x] Create session tracker
- [x] Seed test agencies (HSE + EA) in Docker postgres
- [x] Configure ElectricSQL sync for agencies
- [x] Fix ElectricSQL message format (v1.0 API)
- [x] Verify sync appears in browser console
- [x] Test: Agencies visible in TanStack DB

### Phase 2: Query Layer ✅ COMPLETE
- [x] Fix `Agency` type in `frontend/src/lib/db/schema.ts` (code, base_url, enabled)
- [x] agenciesCollection already existed in `frontend/src/lib/db/index.client.ts`
- [x] Create `frontend/src/lib/stores/agencies.ts` (Svelte store)
- [x] Update `frontend/src/lib/electric/sync.ts` (fix message format for all syncs)
- [x] Create `frontend/src/lib/query/agencies.ts` (useAgenciesQuery, useAgencyByCodeQuery)
- [x] Create `frontend/src/routes/agencies/+page.svelte` (list page with debug panel)
- [x] Test: Both agencies displaying perfectly in UI with real-time sync!

### Phase 3: Create Form ✅ COMPLETE
- [x] Create `frontend/src/routes/admin/agencies/new/+page.svelte`
- [x] Build form with validation (code required, name required)
- [x] Add Phoenix API endpoint `lib/ehs_enforcement_web/controllers/api/agency_controller.ex`
- [x] HTTP POST on form submit
- [x] Test: New agency syncs automatically to UI
- [x] Match LiveView 3-column table design with breadcrumbs
- [x] Add `frontend/postcss.config.js` for Tailwind CSS v4 compilation

### Phase 4: Mutations ✅ COMPLETE
- [x] Add `useCreateAgencyMutation()` to `frontend/src/lib/query/agencies.ts`
- [x] Implement optimistic updates (instant UI feedback)
- [x] Add success/error/pending states to form
- [x] Replace manual fetch with TanStack mutation
- [x] Test: Agency appears instantly, then syncs from server via ElectricSQL

### Phase 5: Full CRUD
- [ ] Edit form
- [ ] Update mutation
- [ ] Delete with confirmation
- [ ] Test complete cycle

## Technical Notes

### Agency Schema (Ash Resource)

**Attributes:**
```elixir
code: :atom (one_of: [:hse, :onr, :orr, :ea]) - unique, immutable
name: :string (required)
base_url: :string (optional)
enabled: :boolean (default: true)
```

**Actions:**
- `create`: accepts [:code, :name, :base_url, :enabled]
- `update`: accepts [:name, :base_url, :enabled] (code immutable)
- `read`, `destroy` (defaults)

**Code Interface:**
- `Agency.create(code, name)` - simplified create
- `Agency.update()` - update action

### Database Schema

```sql
Table "public.agencies"
   Column    |            Type             | Nullable |   Default
-------------+-----------------------------+----------+-----------
 id          | uuid                        | not null | gen_random_uuid()
 code        | text                        | not null |
 name        | text                        | not null |
 base_url    | text                        |          |
 enabled     | boolean                     |          | true
 inserted_at | timestamp without time zone | not null | now()
 updated_at  | timestamp without time zone | not null | now()

Unique constraint: agencies_unique_code_index (code)
```

### Known Agencies (from constraint)
- `:hse` - Health and Safety Executive
- `:onr` - Office for Nuclear Regulation
- `:orr` - Office of Rail and Road
- `:ea` - Environment Agency

### ElectricSQL Configuration

Need to check: `electric` service in `docker-compose.dev.yml`
- Is `agencies` table already in sync configuration?
- May need to add shape definition

## Progress Log

### [11:59 UTC] Session Started & Setup
- ✅ Created GitHub issue #1: https://github.com/shotleybuilder/sertantai-enforcement/issues/1
- ✅ Created session tracker
- ✅ Verified agencies table schema in PostgreSQL
- ✅ Verified Ash resource `EhsEnforcement.Enforcement.Agency` definition
- ✅ Set up phased approach with TodoWrite

### [12:00-12:10] Initial Agency Seeding & Debugging
**Attempt 1: Tidewave MCP Insert**
- Inserted HSE agency via `mcp__tidewave__execute_sql_query`
- ⚠️ Agency created but NOT appearing in frontend
- Issue: ElectricSQL not syncing data

**Investigation:**
- ElectricSQL container running on port 3001 ✅
- Frontend sync starting successfully ✅
- BUT: No agency data in messages

### [12:10-12:15] ElectricSQL Message Format Discovery
**Problem:** `stream.on is not a function` error in sync.ts
**Root Cause:** ElectricSQL v1.0 doesn't use `.on()` for error handling
**Solution:** Removed invalid `stream.on('error')` calls from all syncs

**Problem:** `msg.action` and `msg.value` both undefined
**Root Cause:** ElectricSQL v1.0 uses different message structure:
- ❌ OLD: `msg.action` and `msg.value`
- ✅ NEW: `msg.headers.operation` and `msg.value`
- Control messages have `msg.headers.control` (skip these)

**Solution:** Updated all three sync functions:
```typescript
// Skip control messages
if (msg.headers?.control) return

// Use correct message structure
const operation = msg.headers?.operation  // 'insert' | 'update' | 'delete'
const data = msg.value  // actual row data
```

### [12:15-12:20] Agency Type Schema Mismatch
**Problem:** Agency TypeScript interface didn't match database schema
**Details:**
- Database has: `code`, `name`, `base_url`, `enabled`
- TypeScript had: `id`, `name`, `acronym`, `country`, `website`

**Solution:** Fixed `frontend/src/lib/db/schema.ts`:
```typescript
export interface Agency {
  id: string
  code: string  // atom in Ash: :hse, :onr, :orr, :ea
  name: string
  base_url: string | null
  enabled: boolean
  inserted_at: string
  updated_at: string
}
```

### [12:20-12:26] Database Connection Issue Discovery
**Major Discovery:** Agencies table in Docker container was EMPTY!
**Root Cause:** Tidewave MCP was connecting to a DIFFERENT database instance
- Inserted via Tidewave → went to unknown database
- ElectricSQL reads from Docker container → saw empty table
- Two separate PostgreSQL instances!

**Solution:** Insert directly into Docker container database:
```bash
docker exec ehs_dev_postgres psql -U postgres -d sertantai_enforcement_dev -c "
INSERT INTO agencies (code, name, base_url, enabled)
VALUES
  ('hse', 'Health and Safety Executive', 'https://www.hse.gov.uk', true),
  ('ea', 'Environment Agency', 'https://www.environment-agency.gov.uk', true)
"
```

### [12:26-12:27] 🎉 SUCCESS!
- ✅ Both agencies syncing from PostgreSQL → ElectricSQL → TanStack DB
- ✅ Store showing 2 agencies
- ✅ Query returning 2 agencies
- ✅ UI displaying both agency cards perfectly
- ✅ Real-time sync operational
- ✅ Complete stack validated: PostgreSQL → Electric → TanStack DB → TanStack Query → Svelte UI

### [12:27] Dev Scripts Enhancement
**Added Docker management to start/stop scripts:**
```bash
sert-enf-start --docker  # Start containers + servers
sert-enf-stop --docker   # Stop containers + servers
```

---

## Next Steps

**Immediate:**
1. Seed HSE agency in PostgreSQL
2. Check ElectricSQL logs for sync
3. Verify agency in browser console (TanStack DB)

**Then:**
1. Build agencies query layer
2. Create agencies list page
3. Verify real-time sync works

---

## Files to Create/Update

### To Create
- `frontend/src/lib/db/schema.ts` - Add Agency type
- `frontend/src/lib/stores/agencies.ts` - Svelte store
- `frontend/src/lib/query/agencies.ts` - Query hooks
- `frontend/src/routes/agencies/+page.svelte` - List page
- `frontend/src/routes/agencies/new/+page.svelte` - Create form

### To Update
- `frontend/src/lib/db/index.client.ts` - Add agenciesCollection
- `frontend/src/lib/electric/sync.ts` - Add agencies sync

### Backend (if needed)
- May need API endpoint for agency creation (check existing routes)

---

## Reference

**TanStack Architecture**: `frontend/src/lib/TANSTACK_ARCHITECTURE.md`
**Cases Implementation**: `frontend/src/routes/cases/+page.svelte` (reference pattern)
**GitHub Issue**: https://github.com/shotleybuilder/sertantai-enforcement/issues/1


## Files Created/Updated This Session

### ✅ Frontend - Query Layer
- **frontend/src/lib/stores/agencies.ts** - NEW: Svelte store with add/update/remove helpers
- **frontend/src/lib/query/agencies.ts** - NEW: Query hooks (useAgenciesQuery, useAgencyByCodeQuery)
- **frontend/src/routes/agencies/+page.svelte** - NEW: List page with debug panel

### ✅ Frontend - Schema & Sync  
- **frontend/src/lib/db/schema.ts** - FIXED: Agency interface (code, base_url, enabled)
- **frontend/src/lib/electric/sync.ts** - MAJOR FIX: ElectricSQL v1.0 message format for all syncs

### ✅ Dev Scripts
- **scripts/development/sert-enf-start** - ADDED: --docker flag
- **scripts/development/sert-enf-stop** - ADDED: --docker flag

### ✅ Database
- **Docker postgres agencies table** - POPULATED: HSE and EA agencies

## Key Learnings

### 🔍 ElectricSQL v1.0 Message Format
- Control messages: {headers: {control: 'up-to-date'}} - SKIP
- Data messages: {headers: {operation: 'insert'}, value: data} - PROCESS

### 🗄️ Database Connection Isolation  
- Tidewave MCP != Docker postgres
- Always verify: docker exec ehs_dev_postgres psql...

### ✅ Success Metrics
- 2 agencies syncing in real-time
- Complete stack validated end-to-end
- Reference pattern established for all entities


## [13:00 UTC] Phase 3 Complete - Form Working, Sync Issue Resolved

### Database Naming Inconsistency Discovered
**Problem:** Mixed old/new database names from cloned app:
- `.env.local`: `DB_NAME=ehs_enforcement_dev` (old name)
- `docker-compose.dev.yml`: `POSTGRES_DB=sertantai_enforcement_dev` (new name)
- Result: Phoenix writing to one DB, ElectricSQL reading from another

**Solution:** Standardized to `ehs_enforcement_dev` everywhere:
1. Updated `docker-compose.dev.yml` - both `POSTGRES_DB` and `DATABASE_URL`
2. Kept `.env.local` as `ehs_enforcement_dev`
3. Restarted ElectricSQL container

### PostgreSQL Publication Missing
**Problem:** `ehs_enforcement_dev` had no publication configured
- ElectricSQL requires a publication to know which tables to replicate
- Query showed 0 publications, 0 published tables

**Solution:** Created publication for all core tables:
```sql
CREATE PUBLICATION electric_publication FOR TABLE agencies, cases, offenders, notices;
```

### ElectricSQL Cache Issue
**Problem:** ElectricSQL retained cached shapes from old database
- Showed "Restored filters for 3 shapes" from old setup
- API returned only `snapshot-end` with no data

**Solution:** Clean restart of ElectricSQL container:
```bash
docker compose -f docker-compose.dev.yml rm -f electric
docker compose -f docker-compose.dev.yml up -d electric
```

### API Controller Fix
**Problem:** Controller used incorrect Ash pattern
**Solution:** Updated to use proper `Ash.Changeset.for_create` pattern:
```elixir
Agency
|> Ash.Changeset.for_create(:create, attributes)
|> Ash.create()
```

### Success! Complete Stack Validated ✅
- ✅ Form submission creates agency in PostgreSQL
- ✅ ElectricSQL syncs from PostgreSQL via publication
- ✅ TanStack DB stores in IndexedDB (persistent)
- ✅ TanStack Query provides reactive data
- ✅ UI displays all 4 agencies (HSE, EA, ONR, ORR)
- ✅ Real-time sync operational

**Stack Flow Confirmed:**
PostgreSQL → ElectricSQL → TanStack DB (IndexedDB) → TanStack Query → Svelte UI


## [14:00 UTC] Phase 3.5 - LiveView Styling Applied ✅

### Problem: Svelte UI Didn't Match Production Styling
**User Feedback**: "styling isn't working in my ui" with screenshots showing basic unstyled UI vs production LiveView table

### Missing PostCSS Configuration
**Root Cause**: No `postcss.config.js` file for Tailwind CSS v4
- Tailwind v4 uses `@tailwindcss/postcss` plugin
- Vite needs PostCSS config to compile Tailwind classes
- Without it, all Tailwind classes were ignored

**Solution**: Created `frontend/postcss.config.js`:
```javascript
export default {
  plugins: {
    '@tailwindcss/postcss': {}
  }
}
```

### Matched Production LiveView Styling

**Updated `/admin/agencies` List Page**:
- White header with shadow containing title and buttons
- "Back to Dashboard" (bordered) + "New Agency" (blue) buttons
- Full 8-column table: ID, Code, Name, Base URL, Enabled, Inserted At, Updated At, Actions
- Blue badges for agency codes (`HSE`, `EA`, `ONR`, `ORR`)
- Green/Red badges for enabled status (`Yes`/`No`)
- Edit (green pencil) and Delete (red trash) action icons
- Row hover effects (`hover:bg-gray-50`)
- Empty state with centered icon and CTA

**Updated `/admin/agencies/new` Form Page**:
- Breadcrumb navigation with icons (Agencies → New)
- Three-column table layout (Field | Description | Value)
- Alternating row colors (white / `bg-gray-50`)
- Form fields embedded in table rows with contextual help text
- Action buttons in footer (Create Agency + Cancel)
- Success/error message display with icons

**Result**: Pixel-perfect match to production Phoenix LiveView app! ✅

### Files Modified
- `frontend/postcss.config.js` - NEW: PostCSS config for Tailwind v4
- `frontend/src/routes/admin/agencies/+page.svelte` - Table layout with LiveView styling
- `frontend/src/routes/admin/agencies/new/+page.svelte` - 3-column form layout

### Git Commit
```
feat: match LiveView styling for agency CRUD pages
- 8-column table layout with badges and action icons
- 3-column form layout with breadcrumbs
- PostCSS config for Tailwind CSS v4 compilation
```
Commit: `6aca2cf`


## [15:00 UTC] Phase 4 Complete - TanStack Mutations with Optimistic Updates ✅

### Mutation Implementation

**Created `useCreateAgencyMutation()` Hook** in `frontend/src/lib/query/agencies.ts`:

**Key Features:**
1. **Optimistic Updates** - Instant UI feedback
   - Creates temporary agency with `temp-${timestamp}` ID
   - Adds to Svelte store immediately
   - User sees change instantly (local-first!)
   - Cancels outgoing queries to prevent overwrite

2. **Success Handling** - Server response integration
   - Replaces optimistic agency with real server data
   - ElectricSQL syncs actual data from PostgreSQL
   - Queries invalidated to show latest state
   - Seamless transition from temp to real ID

3. **Error Rollback** - Automatic failure recovery
   - Rolls back to snapshot of previous state
   - Shows error message to user
   - No orphaned optimistic data left in UI
   - User can retry immediately

4. **Type Safety** - Full TypeScript interfaces
   - `CreateAgencyInput` type for mutation variables
   - `CreateAgencyResponse` for API response
   - Proper error types throughout

**Updated Form** to use mutation:
- Replaced manual `fetch()` with `$createMutation.mutate()`
- Reactive states: `$createMutation.isPending`, `isSuccess`, `isError`
- Dynamic button states: "Creating..." → "Created!" → redirect
- Success banner with green checkmark
- Error banner with red icon and message

### Optimistic Update Flow
```
User submits form
  ↓
[Instant] Optimistic Update
  ├─ Temporary agency added to store
  ├─ UI updates immediately (local-first!)
  └─ User sees their change right away
  ↓
[Background] API Request
  ├─ POST to /api/agencies
  └─ Phoenix creates in PostgreSQL
  ↓
[Success Path]
  ├─ Replace temp ID with real server ID
  ├─ ElectricSQL syncs from PostgreSQL
  ├─ TanStack DB gets real data
  └─ UI shows final authoritative state
  ↓
[Error Path - if any]
  ├─ Rollback optimistic update
  ├─ Restore previous state
  ├─ Show error message
  └─ User can retry
```

### Complete Stack Validated ✅
**Optimistic → Server → Sync → Final State**
```
Form Submit
  → Optimistic: temp agency in UI instantly
  → API: POST to Phoenix backend
  → PostgreSQL: agency created with real ID
  → ElectricSQL: syncs via logical replication
  → TanStack DB: stores in IndexedDB
  → TanStack Query: invalidates and refetches
  → UI: seamless update to real data
```

### Reference Pattern Established
This implementation serves as the **reference pattern** for:
- Offenders CRUD
- Notices CRUD
- Cases CRUD
- All future entity management pages

**Pattern includes:**
- TanStack Query hooks for reads
- TanStack Mutation hooks for writes
- Optimistic updates for instant feedback
- ElectricSQL sync for offline-first
- LiveView-matched styling
- Proper error handling and rollback


## Files Created/Updated This Session (Complete List)

### ✅ Frontend - Query & Mutation Layer
- **frontend/src/lib/query/agencies.ts** - UPDATED: Added `useCreateAgencyMutation()` with optimistic updates
- **frontend/src/routes/admin/agencies/new/+page.svelte** - UPDATED: Uses TanStack mutation instead of manual fetch

### ✅ Frontend - Styling & Configuration
- **frontend/postcss.config.js** - NEW: Required for Tailwind CSS v4 compilation
- **frontend/src/routes/admin/agencies/+page.svelte** - UPDATED: Table layout matching LiveView
- **frontend/src/routes/admin/agencies/new/+page.svelte** - UPDATED: 3-column form matching LiveView

### Previously Created (Earlier in Session)
- **frontend/src/lib/stores/agencies.ts** - Svelte store with helpers
- **frontend/src/lib/query/agencies.ts** - Query hooks (useAgenciesQuery)
- **frontend/src/lib/db/schema.ts** - Fixed Agency interface
- **frontend/src/lib/electric/sync.ts** - ElectricSQL v1.0 message format
- **lib/ehs_enforcement_web/controllers/api/agency_controller.ex** - API endpoint
- **lib/ehs_enforcement_web/router.ex** - API routes


## Next Steps (Phase 5)

### Full CRUD Completion
- [ ] Edit form (`/admin/agencies/:id/edit`)
- [ ] `useUpdateAgencyMutation()` with optimistic updates
- [ ] Delete functionality with confirmation modal
- [ ] `useDeleteAgencyMutation()` with optimistic removal
- [ ] Test complete CRUD cycle

### Testing & Validation
- [ ] Test offline behavior (disconnect network, create agency, reconnect)
- [ ] Verify ElectricSQL sync recovers from offline state
- [ ] Test optimistic update rollback on server error
- [ ] Validate conflict resolution if multiple clients editing

### Documentation & Patterns
- [ ] Document mutation patterns in `TANSTACK_ARCHITECTURE.md`
- [ ] Create reference examples for other entities
- [ ] Update GitHub issue with completion status

