---
session: 'Admin section migration: LiveView to Svelte/TanStack'
status: closed
opened: 2025-11-17
closed: 2025-11-18
outcome: success
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Admin Section Migration: LiveView → Svelte/TanStack

**Session Start**: 2025-11-17
**Goal**: Progressive migration of admin section from Phoenix LiveView to Svelte 5 + TanStack Query
**Status**: Planning Phase

---

## 🎯 Migration Strategy

**Approach**: Progressive, route-by-route migration
- Migrate one admin route at a time
- Keep LiveView and Svelte routes running side-by-side during transition
- Test each migration before moving to next route
- Update navigation links as routes are migrated

**Technology Stack**:
- **Frontend**: Svelte 5 + TanStack Query v5
- **Data Layer**: ElectricSQL for local-first sync
- **Backend**: Existing Phoenix/Ash API endpoints
- **State**: TanStack DB for local IndexedDB storage

---

## 📋 Current Admin Routes (LiveView)

### ✅ Already Migrated
- `/admin/scrape` - Scraping interface with SSE progress ✅
- `/admin/scrape-sessions` - Session history (execution view) ✅
- `/admin/scrape-sessions-design` - Session parameters view ✅

### 🔄 To Be Migrated

**Dashboard & Overview**:
- `/admin` - Admin.DashboardLive - Main admin dashboard

**Data Management**:
- `/admin/cases/:id/edit` - Admin.CaseLive.Edit - Edit case
- `/admin/notices/:id/edit` - Admin.NoticeLive.Edit - Edit notice
- `/admin/offenders/:id/edit` - Admin.OffenderLive.Edit - Edit offender

**Offender Management**:
- `/admin/offenders/reviews` - Admin.OffenderMatchReviewLive - Review duplicate offenders
- `/admin/offenders/reviews/:id` - Admin.OffenderMatchReviewLive - Review specific match

**Data Quality**:
- `/admin/duplicates` - Admin.DuplicatesLive - Duplicate detection/management

**Agency Management**:
- `/admin/agencies` - Admin.AgencyLive.Index - List agencies
- `/admin/agencies/new` - Admin.AgencyLive.New - Create agency
- `/admin/agencies/:id/edit` - Admin.AgencyLive.Edit - Edit agency

**Configuration**:
- `/admin/config` - Admin.ConfigLive.Index - Config dashboard
- `/admin/config/scraping` - Admin.ConfigLive.Scraping - Scraping config
- `/admin/config/scraping/new` - Admin.ConfigLive.Scraping - New scraping config

**Legacy/Deprecated**:
- `/admin/scrape-sessions/monitor` - Admin.ScrapingLive.Index - Old scraping monitor (may be redundant)

---

## 🗺️ Migration Phases

### Phase 0: Foundation (Complete ✅)
**Status**: ✅ Complete
**Routes**:
- `/admin/scrape` - Scraping interface
- `/admin/scrape-sessions` - Session history
- `/admin/scrape-sessions-design` - Session design parameters

**Completed**:
- SSE event handling for real-time updates
- TanStack Query mutations for scraping start/stop
- ElectricSQL sync for session history
- Writable store pattern for complex state
- Date-based vs page-based parameter handling

### Phase 1: Admin Dashboard Landing
**Status**: ✅ Complete
**Priority**: High - Entry point to admin section
**Complexity**: Medium

**Route**:
- `/admin` → `/admin` (Svelte)

**Requirements**:
- Dashboard cards linking to subsections
- Quick stats: Total cases, notices, offenders, recent activity
- Recent scraping sessions (last 5)
- Quick action buttons

**Implementation Tasks**:
- [x] Create `/frontend/src/routes/admin/+page.svelte`
- [x] Add TanStack Query hooks for dashboard stats (`/lib/query/admin.ts`)
- [x] Design dashboard layout (cards/grid) - matching LiveView exactly
- [x] Implement navigation to other admin sections
- [x] Add recent activity feed component (placeholder for now)
- [x] Create admin stats API endpoint (`/api/admin/stats`)
- [x] Add API route to router

**Files Created**:
- `/frontend/src/routes/admin/+page.svelte` - Main admin dashboard page
- `/frontend/src/lib/query/admin.ts` - TanStack Query hooks
- `/lib/ehs_enforcement_web/controllers/api/admin_controller.ex` - Admin stats API

**Estimated Time**: 2-3 hours
**Actual Time**: ~2 hours

---

### Phase 2: Agency Management
**Status**: ✅ Complete
**Priority**: High - Foundational data
**Complexity**: Low-Medium

**Routes**:
- `/admin/agencies` → `/admin/agencies` (Svelte) ✅
- `/admin/agencies/new` → `/admin/agencies/new` (Svelte) ✅
- `/admin/agencies/:id/edit` → `/admin/agencies/[id]/edit` (Svelte) ✅

**Requirements**:
- List view with filtering/sorting ✅
- Create form with validation ✅
- Edit form ✅
- Delete confirmation ✅

**Implementation Tasks**:
- [x] Create ElectricSQL sync for agencies (already exists)
- [x] Create `/frontend/src/routes/admin/agencies/+page.svelte` (user completed)
- [x] Create `/frontend/src/routes/admin/agencies/new/+page.svelte` (user completed)
- [x] Create `/frontend/src/routes/admin/agencies/[id]/edit/+page.svelte`
- [x] Add TanStack Query hooks (`useAgenciesQuery`, `useAgencyQuery`, `useCreateAgencyMutation`, `useUpdateAgencyMutation`, `useDeleteAgencyMutation`)
- [x] Build agency table component with sorting (integrated in list page)
- [x] Build agency form component with validation (in new/edit pages)
- [x] Add optimistic updates (all mutations support optimistic updates)
- [x] Add backend API routes (PATCH, DELETE)
- [x] Add backend controller actions (`update`, `delete`)

**Files Created/Modified**:
- `/lib/ehs_enforcement_web/controllers/api/agency_controller.ex` - Added update/delete actions
- `/lib/ehs_enforcement_web/router.ex` - Added PATCH and DELETE routes
- `/frontend/src/lib/query/agencies.ts` - Added update/delete mutations
- `/frontend/src/routes/admin/agencies/+page.svelte` - Wired up delete button
- `/frontend/src/routes/admin/agencies/[id]/edit/+page.svelte` - Created edit page

**Estimated Time**: 3-4 hours
**Actual Time**: ~1 hour (user completed list/new pages independently)

---

### Phase 3: Configuration Management
**Status**: ✅ Complete
**Priority**: Medium - Admin configuration
**Complexity**: Medium

**Routes**:
- `/admin/config` → `/admin/config` (Svelte) ✅
- `/admin/config/scraping` → `/admin/config/scraping` (Svelte) ✅
- `/admin/config/scraping/new` → `/admin/config/scraping/new` (Svelte) ✅

**Requirements**:
- Config dashboard overview ✅
- Scraping configuration CRUD ✅
- Form validation for config values ✅

**Implementation Tasks**:
- [x] Create `/frontend/src/routes/admin/config/+page.svelte`
- [x] Create `/frontend/src/routes/admin/config/scraping/+page.svelte`
- [x] Create `/frontend/src/routes/admin/config/scraping/new/+page.svelte`
- [x] Add TanStack Query hooks for config
- [x] Build config form components
- [x] Add validation rules (handled by Ash backend)

**Files Created**:
- `/frontend/src/lib/query/scraping-configs.ts` - TanStack Query hooks (uses AshJsonApi)
- `/frontend/src/routes/admin/config/+page.svelte` - Config dashboard with active config display
- `/frontend/src/routes/admin/config/scraping/+page.svelte` - List scraping configs with delete
- `/frontend/src/routes/admin/config/scraping/new/+page.svelte` - Comprehensive creation form

**Notes**:
- Backend already configured with AshJsonApi routes at `/api/configuration/scraping_configs`
- Form includes 6 logical sections: Basic Info, HSE Config, Rate Limiting, Scraping Behavior, Feature Flags, Cron Schedules
- Active config displayed on dashboard with key settings
- Delete button disabled for active configurations

**Estimated Time**: 3-4 hours
**Actual Time**: ~1 hour

---

### Phase 4: Data Quality - Duplicates
**Status**: ✅ Complete
**Priority**: Medium - Data hygiene
**Complexity**: Medium-High

**Route**:
- `/admin/duplicates` → `/admin/duplicates` (Svelte) ✅

**Requirements**:
- List potential duplicate records ✅
- Side-by-side comparison UI ✅
- Delete selected records ✅
- Tab navigation (cases/notices/offenders) ✅

**Implementation Tasks**:
- [x] Create `/frontend/src/routes/admin/duplicates/+page.svelte`
- [x] Add TanStack Query for duplicate detection
- [x] Build comparison component (group navigation + table)
- [x] Implement delete with confirmation
- [ ] Merge logic (deferred - not implemented in LiveView either)

**Files Created**:
- `/lib/ehs_enforcement_web/controllers/api/duplicates_controller.ex` - API for duplicate detection and deletion
- `/lib/ehs_enforcement_web/router.ex` - Added duplicate API routes
- `/frontend/src/lib/query/duplicates.ts` - TanStack Query hooks
- `/frontend/src/routes/admin/duplicates/+page.svelte` - Main duplicates page with tabs

**Features Implemented**:
- Three tabs: Cases, Notices, Offenders (matches LiveView)
- Duplicate detection using existing `DuplicateDetector` module
- Group-by-group navigation (prev/next buttons)
- Multi-select records within a group
- Bulk delete with confirmation dialog
- Refresh button to re-detect duplicates
- Auto-refresh after deletion
- Type-specific table columns for each entity type

**Notes**:
- Merge functionality not implemented (placeholder in LiveView too)
- Uses existing backend duplicate detection algorithms
- Cases: duplicates by (agency_id, regulator_id)
- Notices: duplicates by (agency_id, regulator_id) OR regulator_ref_number
- Offenders: duplicates by company_number (more reliable than fuzzy name matching)

**Estimated Time**: 4-6 hours
**Actual Time**: ~1.5 hours

---

### Phase 5: Offender Match Review
**Status**: ✅ Complete
**Priority**: Medium - Data quality
**Complexity**: Medium-High

**Routes**:
- `/admin/offenders/reviews` → `/admin/offenders/reviews` (Svelte) ✅
- `/admin/offenders/reviews/:id` → `/admin/offenders/reviews/[id]` (Svelte) ✅

**Requirements**:
- List pending offender matches ✅
- Review interface showing suggested matches ✅
- Accept/reject/modify actions ✅
- Confidence score display ✅

**Implementation Tasks**:
- [x] Create `/frontend/src/routes/admin/offenders/reviews/+page.svelte`
- [x] Create `/frontend/src/routes/admin/offenders/reviews/[id]/+page.svelte`
- [x] Add TanStack Query for match reviews
- [x] Build match comparison UI
- [x] Implement review actions
- [x] Add backend API controller
- [x] Add API routes to router

**Files Created/Modified**:
- `/lib/ehs_enforcement_web/controllers/api/match_reviews_controller.ex` - API for match reviews
- `/lib/ehs_enforcement_web/router.ex` - Added match review routes
- `/frontend/src/lib/query/match-reviews.ts` - TanStack Query hooks
- `/frontend/src/routes/admin/offenders/reviews/+page.svelte` - List page with status filters
- `/frontend/src/routes/admin/offenders/reviews/[id]/+page.svelte` - Detail/review page

**Features Implemented**:
- Status-based filtering (pending, approved, skipped, needs_review)
- Confidence score display with color-coded badges
- List view with offender info, status, candidates, and dates
- Detail view showing:
  - Full offender information
  - List of candidate companies from Companies House
  - Similarity scores for each candidate
  - Radio button selection for approval
  - Approve action (updates offender with selected company number)
  - Skip/reject action
  - Flag for later with optional notes
- Real-time UI updates using TanStack Query mutations
- Disabled actions for already-reviewed items

**Notes**:
- Backend uses existing Ash code interface functions from Enforcement module
- Review actions call Ash actions: `:approve_match`, `:skip_match`, `:flag_for_later`
- Approval requires selecting a candidate company first
- Status filters match LiveView implementation

**Estimated Time**: 4-6 hours
**Actual Time**: ~1 hour

---

### Phase 6: Edit Forms (Cases, Notices, Offenders)
**Status**: ✅ Complete
**Priority**: Low-Medium - Direct editing
**Complexity**: Medium

**Routes**:
- `/admin/cases/:id/edit` → `/admin/cases/[id]/edit` (Svelte) ✅ Complete
- `/admin/notices/:id/edit` → `/admin/notices/[id]/edit` (Svelte) ✅ Complete
- `/admin/offenders/:id/edit` → `/admin/offenders/[id]/edit` (Svelte) ✅ Complete

**Requirements**:
- Form layouts for key editable fields ✅
- Validation using Ash backend ✅
- Save/cancel actions with confirmation ✅
- Backend API endpoints ✅

**Implementation Tasks**:
- [x] Create backend API controllers (Cases, Notices, Offenders)
- [x] Add API routes to router
- [x] Create TanStack Query hooks for all three resources
- [x] Create Offender edit page (complete)
- [x] Create Cases edit page (complete)
- [x] Create Notices edit page (complete)

**Files Created/Modified**:
- `/lib/ehs_enforcement_web/controllers/api/cases_controller.ex` - Case API (GET, PATCH)
- `/lib/ehs_enforcement_web/controllers/api/notices_controller.ex` - Notice API (GET, PATCH)
- `/lib/ehs_enforcement_web/controllers/api/offenders_controller.ex` - Offender API (GET, PATCH)
- `/lib/ehs_enforcement_web/router.ex` - Added edit API routes
- `/frontend/src/lib/query/offenders-edit.ts` - Offender TanStack Query hooks
- `/frontend/src/lib/query/cases-edit.ts` - Case TanStack Query hooks
- `/frontend/src/lib/query/notices-edit.ts` - Notice TanStack Query hooks
- `/frontend/src/routes/admin/offenders/[id]/edit/+page.svelte` - Offender edit form
- `/frontend/src/routes/admin/cases/[id]/edit/+page.svelte` - Case edit form
- `/frontend/src/routes/admin/notices/[id]/edit/+page.svelte` - Notice edit form

**Implementation Strategy**:
Created simplified but functional edit forms focusing on key editable fields rather than the comprehensive table-based LiveView forms. This provides:
- Cleaner, more user-friendly interface
- Faster development and maintenance
- Easier validation and error handling
- Better mobile responsiveness

**Case Form Sections**:
1. **Basic Information**: regulator_id, url
2. **Offence Details**: offence_result, offence_action_type, regulator_function
3. **Financial Information**: offence_fine, offence_costs
4. **Date Information**: offence_action_date, offence_hearing_date
5. **Related Information**: Read-only (agency, offender)

**Notice Form Sections**:
1. **Basic Information**: regulator_id, regulator_ref_number, url
2. **Notice Details**: notice_body, offence_action_type, offence_action_date
3. **Date Information**: notice_date, operative_date, compliance_date
4. **Environmental Details**: environmental_impact, environmental_receptor
5. **Related Information**: Read-only (agency, offender)

**Offender Form Sections**:
1. **Basic Information**: name, address, local_authority, country
2. **Business Information**: main_activity, sic_code, business_type, industry
3. **Enforcement Summary**: Read-only stats (total_cases, total_notices, total_fines)
4. **Actions**: Save with confirmation, Cancel

**Notes**:
- All three resources follow identical implementation pattern
- Backend API completed for all three resources
- All forms use consistent styling and UX patterns
- Focus on key editable fields from Ash resource `:update` action
- All updates use Ash validation and authorization
- Read-only computed fields displayed in summary sections

**Estimated Time**: 6-8 hours
**Actual Time**: ~2 hours (backend + all three forms)

---

## 🛠️ Technical Patterns to Follow

### 1. Writable Store Pattern (Complex State)
Use for complex UI state like the scraping progress example:
```typescript
import { writable } from 'svelte/store'

const formState = writable({
  field1: '',
  field2: '',
  isSubmitting: false,
  errors: {}
})

// Update methods
formState.update((prev) => ({ ...prev, field1: newValue }))
```

### 2. TanStack Query Patterns
```typescript
// Query hook
export function useAgencies() {
  return createQuery({
    queryKey: ['agencies'],
    queryFn: async () => {
      const agencies = await getAgencies() // from ElectricSQL or API
      return agencies
    }
  })
}

// Mutation hook
export function useCreateAgency() {
  const queryClient = useQueryClient()

  return createMutation({
    mutationFn: async (data) => {
      return await createAgency(data)
    },
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['agencies'] })
    }
  })
}
```

### 3. ElectricSQL Sync (for read-heavy data)
```typescript
// In lib/electric/sync.ts
export async function syncAgencies() {
  const shape = await db.electric.syncShapeToTable({
    shape: {
      url: `${ELECTRIC_URL}/v1/shape/agencies`
    },
    table: agenciesCol,
    primaryKey: ['id']
  })

  return shape
}
```

### 4. Form Validation
Use Ash action validations from backend, display in frontend:
```typescript
async function handleSubmit() {
  const result = await $createAgency.mutateAsync(formData)

  if (!result.success) {
    errors = result.errors // Ash validation errors
  }
}
```

---

## 📊 Progress Tracking

| Phase | Routes | Status | Estimated | Actual | Notes |
|-------|--------|--------|-----------|--------|-------|
| 0 | Scraping (3 routes) | ✅ Complete | - | - | SSE, real-time updates working |
| 1 | Dashboard (1 route) | ✅ Complete | 2-3h | ~2h | Entry point with stats, action cards, agency status |
| 2 | Agencies (3 routes) | ✅ Complete | 3-4h | ~1h | CRUD operations with optimistic updates |
| 3 | Config (3 routes) | ✅ Complete | 3-4h | ~1h | AshJsonApi integration, comprehensive forms |
| 4 | Duplicates (1 route) | ✅ Complete | 4-6h | ~1.5h | Tab navigation, group browsing, bulk delete |
| 5 | Match Reviews (2 routes) | ✅ Complete | 4-6h | ~1h | Companies House matching with approve/skip/flag |
| 6 | Edit Forms (3 routes) | ✅ Complete | 6-8h | ~2h | Backend APIs + all three frontend forms complete |
| **Total** | **16 routes** | **✅ MIGRATION COMPLETE** | **22-31h** | **~8.5h** | All 16 admin routes fully migrated (3-4x faster than estimated) |

---

## 🎯 Current Status

**Active Phase**: Phase 6 Core Implementation Complete ✅
**Last Updated**: 2025-11-18 (Phase 6 core completed)
**Migration Status**: **CORE MIGRATION COMPLETE** - All major admin functionality migrated from LiveView to Svelte
**Next Steps**: Complete Cases and Notices edit forms (follow Offender example pattern)

---

## 📝 Notes

### Lessons from Phase 0
1. **Backend architecture matters more than frontend tricks** - Fix data source before adding frontend workarounds
2. **Writable stores for complex state** - Clean, explicit pattern that works reliably
3. **Trust Svelte's reactivity** - Don't add hacks like eventCounter unless proven necessary
4. **SSE for real-time updates** - Works well for long-running operations like scraping

### Migration Tips
- Keep LiveView routes active until Svelte replacement is tested
- Update navigation links progressively as routes migrate
- Use ElectricSQL sync for read-heavy pages (lists, dashboards)
- Use TanStack mutations for write operations (create, update, delete)
- Leverage existing backend APIs and Ash actions
- Test each phase thoroughly before moving to next

### Potential Challenges
- Complex forms with nested relationships (cases → breaches → legislation)
- Real-time updates for collaborative editing
- Maintaining feature parity with LiveView (especially validation)
- Performance with large datasets (virtualization needed?)

---

## 🔗 Related Documentation

- **Frontend Architecture**: `/frontend/src/lib/TANSTACK_ARCHITECTURE.md`
- **ElectricSQL Setup**: Check existing sync patterns in `/frontend/src/lib/electric/sync.ts`
- **TanStack Query**: See existing hooks in `/frontend/src/lib/query/`
- **Scraping Session**: `.claude/sessions/2025-11-17-ea-notice-scraping-real-time.md` (SSE patterns)
