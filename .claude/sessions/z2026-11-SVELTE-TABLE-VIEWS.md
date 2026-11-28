---
session: Svelte table views design
status: closed
opened: 2025-11-22
closed: 2025-11-23
outcome: success
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Svelte Table Views - Design Document

**Feature**: Saved table configurations (views) for quick reuse
**Target Package**: `@shotleybuilder/svelte-table-views` (future extraction)
**Storage**: TanStack DB (local-only for anonymous users)
**Current Status**: Design phase

---

## Product Vision

Enable users to save table configurations as named "views" for instant recall. Transform the data table from a disposable query result into a personalized analysis workspace.

**User Value Proposition**:
- "I ask this same question every week" → Save it once, click to reload
- "My boss needs this exact report" → Share view configuration
- "I spent 10 minutes setting up these columns" → Don't lose that work

---

## Key Design Decisions

### 1. Drop AI/User Origin Distinction ✅

**Decision**: Save unified table state without tracking who set what (AI vs user).

**Rationale**:
- User doesn't care about config origin - they care about final state
- Simpler mental model: "This is my saved view"
- Reduces implementation complexity (no merge strategies, no dual-colored chips)
- Clearer semantics: One source of truth

**Impact**:
```typescript
// BEFORE (complex):
interface SavedView {
  aiConfig: { filters: [], sort: null }     // What AI generated
  userConfig: { filters: [], sort: {...} }  // What user changed
}

// AFTER (simple):
interface SavedView {
  config: { filters: [], sort: {...} }  // Final state (who cares who set it?)
}
```

**Trade-off**: Can't "reset to AI config" - but do users want this? No clear use case.

### 2. Build In-App, Extract to Package Later ✅

**Decision**: Implement as feature in `sertantai-enforcement` first, then extract to npm package.

**Rationale**:
- **Fast iteration**: Real usage reveals what works
- **Edge case discovery**: Production use > speculation
- **API refinement**: Get the interface right before committing to public API
- **Clean boundaries**: Forces good design (if it can be a package, it's well-architected)

**Extraction Timeline**:
- **Phase 1** (Now): Build in `/frontend/src/lib/components/table-views/`
- **Phase 2** (After 2-3 months usage): Extract to `@shotleybuilder/svelte-table-views`
- **Phase 3**: Publish to npm as companion to `@shotleybuilder/svelte-table-kit`

**Package Structure** (future):
```
@shotleybuilder/svelte-table-views/
├── src/
│   ├── stores/
│   │   └── views.ts              # ViewStore (TanStack DB backed)
│   ├── components/
│   │   ├── ViewSelector.svelte   # Dropdown to select views
│   │   ├── SaveViewModal.svelte  # Modal to save new view
│   │   └── ViewManager.svelte    # Manage/delete/rename views
│   ├── types.ts                  # SavedView interface
│   └── index.ts                  # Public API
├── README.md
└── package.json
```

**Integration Example** (future package):
```svelte
<script>
  import { TableKit } from '@shotleybuilder/svelte-table-kit'
  import { TableViews } from '@shotleybuilder/svelte-table-views'

  let table
</script>

<TableViews
  {table}
  storageKey="my_app_views"
  on:viewLoad={(e) => console.log('Loaded:', e.detail)}
/>

<TableKit bind:this={table} {data} {columns} />
```

### 3. TanStack DB for Local Storage ✅

**Decision**: Use TanStack DB with `localStorageCollectionOptions` for anonymous user storage.

**Rationale**:
- ✅ **Already in use**: App uses TanStack DB for cases, agencies, offenders (`frontend/src/lib/db/index.client.ts`)
- ✅ **IndexedDB under the hood**: Non-blocking, async, 50MB+ storage
- ✅ **Reactive queries**: Auto-updates UI when views change
- ✅ **Consistent patterns**: Same API as other collections in app
- ✅ **ElectricSQL compatible**: Works alongside synced tables
- ✅ **Local-only**: Perfect for anonymous users (no backend needed)
- ✅ **Migration path**: Easy to add backend sync later via ElectricSQL

**TanStack DB Implementation**:

```typescript
// frontend/src/lib/db/index.client.ts (extend existing)

import { createCollection, localStorageCollectionOptions } from '@tanstack/db'
import type { Collection } from '@tanstack/db'

interface SavedView {
  id: string                    // UUID
  name: string                  // User-provided name
  description?: string          // Optional description

  // Complete table configuration
  config: {
    filters: FilterCondition[]
    sort: SortConfig | null
    columns: string[]
    columnOrder: string[]
    columnWidths: Record<string, number>
    pageSize: number
    grouping?: string[]
  }

  // Optional: Original query for reference/rerun
  originalQuery?: string

  // Metadata
  createdAt: number
  updatedAt: number
  usageCount: number
  lastUsed: number
}

let savedViewsCol: Collection<SavedView, string> | null = null

async function ensureSavedViewsCollection() {
  if (!browser) {
    throw new Error('TanStack DB collections can only be initialized in the browser')
  }

  if (savedViewsCol) return

  savedViewsCol = createCollection(
    localStorageCollectionOptions<SavedView, string>({
      storageKey: 'ehs-enforcement-saved-views',
      getKey: (item) => item.id,
    })
  )
}

export async function getSavedViewsCollection(): Promise<Collection<SavedView, string>> {
  await ensureSavedViewsCollection()
  return savedViewsCol!
}
```

**Why NOT Dexie or plain IndexedDB?**
- TanStack DB already in project (no new dependency)
- Reactive by default (Svelte stores just work)
- Consistent with existing patterns
- Less boilerplate

**Why NOT localStorage?**
- Synchronous (blocks main thread)
- 5MB limit (too small for many views)
- No querying support (orderBy, filter)

**Why NOT backend storage (Phase 1)?**
- Faster implementation (no API endpoints, auth, permissions)
- Works offline perfectly
- No user account required (anonymous usage)
- Easy migration path when ready (ElectricSQL can sync TanStack DB collections)

---

## Data Model

### SavedView Interface (Simplified)

```typescript
interface SavedView {
  // Identity
  id: string                    // UUID v4
  name: string                  // "High-value HSE cases 2024"
  description?: string          // "Cases with fines over £50k from HSE in 2024"

  // Table Configuration (single source of truth)
  config: {
    filters: FilterCondition[]              // All filters (AI + user modifications)
    sort: SortConfig | null                 // Current sort state
    columns: string[]                       // Visible columns
    columnOrder: string[]                   // Column order
    columnWidths: Record<string, number>    // User-resized widths
    pageSize: number                        // Pagination setting
    grouping?: string[]                     // Grouped columns (if enabled)
  }

  // Optional: Keep original NL query for reference
  originalQuery?: string        // "Show me HSE cases with fines over £50k from 2024"

  // Metadata
  createdAt: number             // Timestamp (Date.now())
  updatedAt: number             // Last modified timestamp
  usageCount: number            // How many times view was loaded
  lastUsed: number              // Last time view was loaded
}

// Supporting types (from TableKit)
interface FilterCondition {
  columnId: string
  operator: 'equals' | 'contains' | 'greaterThan' | 'lessThan' | 'between' | 'in'
  value: any
}

interface SortConfig {
  columnId: string
  direction: 'asc' | 'desc'
}
```

**Key Simplifications**:
- ✅ No `aiConfig` vs `userConfig` separation
- ✅ Single `config` object (final state)
- ✅ `originalQuery` is optional metadata (for rerun feature)

---

## User Journey

### Primary Flow

1. **User asks NL query**: "Show me HSE cases with fines over £50k from 2024"
2. **AI translates**: Table configured with filters, sort, columns, column order
3. **User refines**:
   - Reorders columns (drag and drop)
   - Resizes columns (drag column edges)
   - Adds manual filter (offence_action_type = "Conviction")
   - Changes sort (by offence_fine descending)
4. **User saves**: Clicks "Save View" button
5. **Modal prompts**: Enter name "High-value HSE cases 2024"
6. **View saved**: Stored in TanStack DB (IndexedDB)
7. **View appears**: In "Saved Views" dropdown
8. **Later session**: User selects view from dropdown → Table instantly reconfigures

### Secondary Flows

**View Management**:
- **Rename view**: Right-click view in dropdown → "Rename" → Update name
- **Delete view**: Right-click view in dropdown → "Delete" → Confirm
- **Update view**: Load view → Modify table → "Update 'View Name'" button
- **Duplicate view**: Load view → "Save as New" → Creates copy with new name

**View Discovery**:
- **Recent views**: Top 5 most recently used views shown first
- **Search views**: Type in dropdown to filter by name
- **Sort options**: Recent, Most Used, Alphabetical, Newest

---

## Edge Cases & Solutions

### 1. Conflicting Configurations
**Scenario**: User modifies AI config, saves as view, then re-runs same NL query.

**Solution**:
- New query creates new temporary config (doesn't touch saved view)
- User sees notification: "Similar to saved view: High-value HSE cases"
- Options: "Load saved view" | "Update saved view" | "Ignore"

### 2. Column Availability Changes
**Scenario**: Saved view references columns that no longer exist (schema change).

**Solution**:
- On load, validate all `config.columns` exist in current schema
- Filter out missing columns
- Show warning: "2 columns from 'View Name' are no longer available"
- Auto-update view config (remove missing columns)
- User can "Update view" to save changes or "Delete view"

### 3. Filter Value Type Changes
**Scenario**: Saved filter uses `offence_fine > 50000` but field changed type.

**Solution**:
- Type validation on load
- Show error badge on filter chip: ⚠️ "Incompatible filter"
- Disable filter (don't apply)
- Allow user to edit or remove filter

### 4. View Name Conflicts
**Scenario**: User tries to save view with duplicate name.

**Solution**:
- Check for existing name before save
- Prompt: "View 'HSE Cases 2024' already exists. Overwrite or rename?"
- Options: "Overwrite" | "Rename to 'HSE Cases 2024 (2)'" | "Cancel"

### 5. Storage Limits
**Scenario**: User saves 100 views, approaches IndexedDB quota.

**Solution**:
- Monitor storage usage
- Soft limit: 50 views
- Show warning at 40 views: "Storage 80% full (40/50 views)"
- Offer "Delete unused views" sorted by lastUsed
- Hard limit: Prevent save beyond 50 views (suggest deleting old ones)
- Future: Migrate to backend storage for unlimited views

### 6. Dropdown UX - Many Views
**Scenario**: User has 30+ saved views, dropdown becomes unwieldy.

**Solution**:
- **Search**: Filter views by name as user types
- **Grouping**:
  - "Recent" (last 7 days, top 5)
  - "Favorites" (future feature)
  - "All Views" (alphabetical by default)
- **Sort options**: Last Used | Most Used | Alphabetical | Newest
- **Virtual scrolling**: Only render visible items (performance)
- **Keyboard navigation**: Arrow keys, Enter to select

### 7. View Sharing (Future)
**Scenario**: User wants to share view with teammate.

**Solution (Phase 1 - Local Only)**:
- "Export view" → Download JSON file
- "Import view" → Upload JSON file
- No backend sharing yet

**Solution (Phase 2 - Backend Storage)**:
- Add `isPublic` flag to SavedView
- Public views: Accessible to team via unique URL
- Permissions: Owner (edit) | Viewer (read-only)

### 8. View Modification Workflow
**Scenario**: User loads saved view, makes tweaks. Should they update or save new?

**Solution**:
- Track if current config differs from loaded view
- Show indicator: "Modified from: High-value HSE cases ✏️"
- "Save View" button becomes split button:
  - Primary: "Update 'High-value HSE cases'"
  - Secondary: "Save as New View"

### 9. Performance - Many Views
**Scenario**: Loading 50 views from IndexedDB on page mount.

**Solution**:
- **Lazy metadata load**: Only load `id`, `name`, `lastUsed` for dropdown
- **Full config load**: Only when view is selected
- **Reactive queries**: TanStack DB handles subscription efficiently
- **Indexing**: IndexedDB indexes on `lastUsed`, `createdAt` for fast sorting

### 10. Deleted Data References
**Scenario**: Saved view filters for specific case IDs that were deleted.

**Solution**:
- Filters still apply (won't break app)
- Result: 0 rows displayed
- No special handling needed (graceful degradation)

---

## UI Components

### 1. View Selector Dropdown

**Location**: Top-left of data table, before search bar

**States**:
- Default: "Saved Views" (no view loaded)
- Loaded: "📊 High-value HSE cases" (view name)
- Modified: "📊 High-value HSE cases ✏️" (unsaved changes)

**Structure**:
```
┌─────────────────────────────────────────┐
│ 📊 Saved Views ▼                        │
├─────────────────────────────────────────┤
│ 🔍 [Search views...]                    │
├─────────────────────────────────────────┤
│ RECENT                                  │
│  • High-value HSE 2024                  │
│  • SEPA violations 2023                 │
│  • EA Q1 Enforcement                    │
├─────────────────────────────────────────┤
│ ALL VIEWS (Sort: Last Used ▼)           │
│  • Another view name                    │
│  • Environmental incidents              │
│  • Fine comparisons 2023                │
│     [👁️ Load] [✏️ Rename] [🗑️ Delete]   │
├─────────────────────────────────────────┤
│ [+ New View] [⚙️ Manage Views]          │
└─────────────────────────────────────────┘
```

**Interactions**:
- Click view name → Load view
- Right-click view → Context menu (Load, Rename, Delete, Duplicate)
- Hover actions → Show action buttons
- Search → Filter list as user types
- Sort dropdown → Change sort order

### 2. Save View Button

**Location**: Top-right of table controls, next to Export/Settings

**States**:
- **Default**: "Save View" (no view loaded, or new AI query)
- **Modified**: "Save View ✏️" (loaded view has changes)
- **Loaded**: Split button dropdown:
  - "Update 'View Name'"
  - "Save as New View"

**Visual**:
```
┌────────────────┐
│ 💾 Save View   │  ← Default state
└────────────────┘

┌────────────────┐
│ 💾 Save View ✏️│  ← Modified state (pulsing badge)
└────────────────┘

┌─────────────────────────────┐
│ ✓ Update 'HSE Cases' ▼      │  ← Loaded view (split button)
├─────────────────────────────┤
│ Update 'HSE Cases'           │
│ Save as New View             │
└─────────────────────────────┘
```

### 3. Save View Modal

**Triggered by**: Click "Save View" button

**Fields**:
- Name (required, max 100 chars)
- Description (optional, max 500 chars)
- Preview: Show what's being saved (filter count, column count, etc.)

**Layout**:
```
┌───────────────────────────────────────────┐
│  💾 Save Table View                       │
├───────────────────────────────────────────┤
│                                           │
│  Name *                                   │
│  ┌─────────────────────────────────────┐ │
│  │ High-value HSE cases 2024           │ │
│  └─────────────────────────────────────┘ │
│                                           │
│  Description (optional)                   │
│  ┌─────────────────────────────────────┐ │
│  │ HSE enforcement actions with fines  │ │
│  │ over £50,000 from 2024              │ │
│  └─────────────────────────────────────┘ │
│                                           │
│  This view includes:                      │
│  ✓ 3 active filters                      │
│  ✓ Sort by: Fine (descending)            │
│  ✓ 8 visible columns (custom order)      │
│  ✓ Column widths                         │
│                                           │
│  ┌───────────────────────────────────┐  │
│  │ [Cancel]              [Save View] │  │
│  └───────────────────────────────────┘  │
└───────────────────────────────────────────┘
```

**Validation**:
- Name required (min 1 char)
- Check for duplicate names → Prompt to overwrite or rename
- Max 50 views → Show error "Storage limit reached"

### 4. View Manager (Future Phase)

**Triggered by**: Click "Manage Views" in dropdown footer

**Features**:
- Grid/list view of all saved views
- Sort by: Name, Created, Last Used, Usage Count
- Filter by: Has filters, Has custom columns, etc.
- Bulk actions: Delete selected, Export selected
- View details: Created date, usage stats, preview config

**Layout** (Future):
```
┌─────────────────────────────────────────────────┐
│ Manage Saved Views                    [✕ Close] │
├─────────────────────────────────────────────────┤
│ [Search...] Sort: Last Used ▼  [Export] [Delete]│
├─────────────────────────────────────────────────┤
│ ☐ High-value HSE 2024                  3 uses   │
│   3 filters • 8 columns • Last: 2 days ago      │
│   [Load] [Rename] [Duplicate] [Delete]          │
├─────────────────────────────────────────────────┤
│ ☐ SEPA violations 2023                 12 uses  │
│   2 filters • 6 columns • Last: 1 week ago      │
│   [Load] [Rename] [Duplicate] [Delete]          │
├─────────────────────────────────────────────────┤
│ ...                                             │
└─────────────────────────────────────────────────┘
```

---

## Implementation Phases

**Current Status**: Phase 4.1 ✅ Complete | Phase 4.2 ✅ Complete | Phase 4.3 ✅ Complete | Phase 4.4 ✅ Complete

**Summary**:
- ✅ Full feature set implemented and tested
- ✅ TanStack DB reactive storage (migrated from localStorage)
- ✅ Save, load, update, duplicate, rename, delete views
- ✅ Search with live filtering
- ✅ Recent views section (last 7 days, top 5)
- ✅ Usage tracking (usageCount, lastUsed)
- ✅ Split button (Update View | Save New) when view modified
- ✅ Column validation with user-friendly alerts
- ✅ Keyboard navigation (Arrow keys, Enter, Escape)
- ✅ Duplicate view with auto-generated unique names
- ✅ **Extracted to npm packages**:
  - `svelte-table-views-tanstack@0.1.2` (view management)
  - `@shotleybuilder/svelte-table-kit@0.6.0` (toolbar slot integration)
- ✅ **Production ready and in use**
- 🎯 **All phases complete!**

### Phase 4.1: Basic Save/Load (1-2 sessions) ✅ **COMPLETE**

**Goal**: Users can save and load views

**Tasks**:
- ✅ Create `SavedView` TypeScript interface
- ✅ Extend TanStack DB with `savedViewsCollection` (scaffolded for future migration)
- ✅ Create `saved-views.ts` Svelte store (localStorage implementation)
- ✅ Build `SaveViewModal.svelte` component
- ✅ Build `ViewSelector.svelte` dropdown component
- ✅ Add "Save View" button to data table
- ✅ Implement save flow: Capture config → Open modal → Save to localStorage
- ✅ Implement load flow: Select view → Apply config to TableKit
- ✅ Handle view deletion (with confirmation)

**Acceptance Criteria**:
- ✅ User can save current table config as named view
- ✅ Saved views appear in dropdown
- ✅ Clicking view loads config and updates table
- ✅ Can delete views

**Implementation Notes**:
- Used **localStorage** instead of TanStack DB for Phase 4.1 (simpler, faster)
- TanStack DB collection scaffolded in `db/index.client.ts` for future migration
- Store auto-syncs to localStorage on changes
- 50-view storage limit enforced
- Duplicate name detection implemented
- Commit: `ece2680`

**Files Created**:
```
frontend/src/lib/
├── db/
│   ├── schema.ts                       (added SavedView interface)
│   └── index.client.ts                 (scaffolded savedViewsCollection)
├── stores/
│   └── saved-views.ts                  (Svelte store with localStorage)
└── components/
    └── table-views/
        ├── SaveViewModal.svelte        (save UI with validation)
        ├── ViewSelector.svelte         (dropdown with search/delete)
        └── types.ts                    (TypeScript interfaces)
```

### Phase 4.2: View Management (1 session) ✅ **COMPLETE**

**Goal**: Users can manage views (rename, search, sort)

**Tasks**:
- ✅ Add rename functionality (inline edit in dropdown)
- ✅ Add search/filter in dropdown (live search)
- ✅ Add sort options (Alphabetical in "All Views")
- ✅ Implement usage tracking (increment `usageCount` and `lastUsed`)
- ✅ Group views: Recent (last 7 days) | All Views
- [ ] Add keyboard shortcuts (Arrow keys, Enter to select) - **Deferred to 4.3**

**Acceptance Criteria**:
- ✅ User can rename views without deleting/recreating (inline edit)
- ✅ User can search views by name (live filtering)
- ✅ Views sorted alphabetically in "All Views" section
- ✅ Recent views (last 7 days, top 5) shown in separate section
- ✅ Usage tracking implemented (usageCount, lastUsed)

**Implementation Notes**:
- Inline rename with Enter/Escape keyboard support
- Search filters both Recent and All Views sections
- Recent views: last 7 days, sorted by lastUsed desc, limited to top 5
- All views: sorted alphabetically
- Usage stats displayed (filter count, usage count)
- Active view highlighted with indigo background
- Hover actions (rename, delete) with icon buttons
- Included in Phase 4.1 commit: `ece2680`

### Phase 4.3: Advanced Features (1-2 sessions) ✅ **COMPLETE**

**Goal**: Polish and power-user features

**Tasks**:
- ✅ "Update view" vs "Save as new" split button logic
- ✅ Show modification indicator ("Modified from: View Name ✏️") - `activeViewModified` store
- ❌ Export view as JSON file - **INTENTIONALLY EXCLUDED** (doesn't belong in table views package)
- ❌ Import view from JSON file - **INTENTIONALLY EXCLUDED** (doesn't belong in table views package)
- ✅ Storage limit handling (block at 50 views in SaveViewModal)
- ✅ Column validation on load (handle missing columns)
- ✅ Duplicate view feature
- ✅ Empty states (no views saved yet) - implemented in ViewSelector
- ✅ Keyboard shortcuts (Arrow keys, Enter to select)

**Acceptance Criteria**:
- ✅ User knows when loaded view has been modified (split button appears)
- ✅ User can choose to update existing view or save as new (split button)
- ❌ User can export/import views as JSON - **INTENTIONALLY EXCLUDED**
- ✅ User blocked at storage limit (50 views max)
- ✅ Missing columns handled gracefully (alert + auto-fix)

**Implementation Notes**:
- **Split Button**: Shows "Update View | Save New" when active view is modified
- **Column Validation**: Filters invalid columns, shows alert with missing column names
- **Duplicate Feature**: Blue duplicate icon, auto-generates unique names ("View (Copy)", etc.)
- **Keyboard Navigation**: Arrow keys navigate, Enter selects, Escape closes, visual ring highlight
- **Modification Tracking**: `activeViewModified` store + split button UI
- **Storage Limit**: Enforced in SaveViewModal (50 views max)
- **Empty States**: User-friendly messaging in ViewSelector
- **Delete Confirmation**: Prevents accidental deletion
- Commit: `5743312`

### Phase 4.4: Package Extraction ✅ **COMPLETE**

**Goal**: Extract to `svelte-table-views-tanstack` npm package (TanStack DB version)

**Tasks**:
- ✅ Create new package repository (`svelte-table-views-tanstack`)
- ✅ Define public API (stores, components, types)
- ✅ Migrate to TanStack DB for reactive storage
- ✅ Fix TanStack DB API compatibility (`toArray` property vs `getAllValues()`)
- ✅ Add Tailwind CSS support with `@source` directive
- ✅ Write comprehensive README documentation
- ✅ Publish to npm as `svelte-table-views-tanstack@0.1.2`
- ✅ Update `svelte-table-kit` to v0.6.0 with `toolbar-left` slot
- ✅ Integrate packages in production app

**Acceptance Criteria**:
- ✅ Package works with any TanStack Table setup
- ✅ Fully typed with TypeScript
- ✅ Zero breaking changes when migrating from in-app version
- ✅ Published to npm with good documentation

**Implementation Notes**:
- **Package**: `svelte-table-views-tanstack` v0.1.2 (published to npm)
- **Storage**: TanStack DB with `localStorageCollectionOptions` (reactive, persistent)
- **Components**: `ViewSelector.svelte`, `SaveViewModal.svelte`
- **Stores**: `saved-views.ts` with reactive TanStack DB integration
- **Bug Fix**: Updated `collection.getAllValues()` → `collection.toArray` (TanStack DB v0.5.0 API)
- **Styling**: Added `@source` directive to scan package for Tailwind classes
- **Integration**: Uses `svelte-table-kit@0.6.0` toolbar-left slot for unified control bar
- **Commits**:
  - svelte-table-views: `0.1.0` → `0.1.2` (TanStack DB fix)
  - svelte-table-kit: `0.5.1` → `0.6.0` (toolbar slot)
  - Frontend integration: `a0c8252`

**Published Package Structure**:
```
svelte-table-views-tanstack@0.1.2/
├── dist/
│   ├── stores/
│   │   └── saved-views.js         # TanStack DB backed store
│   ├── components/
│   │   ├── ViewSelector.svelte    # Dropdown with search/actions
│   │   └── SaveViewModal.svelte   # Save/update UI
│   ├── types/
│   │   ├── index.d.ts             # TypeScript definitions
│   │   └── types.d.ts             # SavedView, TableConfig types
│   └── index.js                   # Public API exports
├── README.md                       # Comprehensive documentation
└── package.json                   # npm package metadata
```

**Integration Example** (implemented in production):
```svelte
<script>
  import { TableKit } from '@shotleybuilder/svelte-table-kit'
  import { ViewSelector, SaveViewModal, viewActions } from 'svelte-table-views-tanstack'
</script>

<TableKit {data} {columns}>
  <!-- Add saved views to toolbar -->
  <svelte:fragment slot="toolbar-left">
    <ViewSelector on:viewSelected={handleViewSelected} />
    <button on:click={handleSaveView}>Save View</button>
  </svelte:fragment>
</TableKit>

<SaveViewModal bind:open={showModal} {config} on:save={handleViewSaved} />
```

**Key Features**:
- ✅ TanStack DB reactive storage (auto-updates UI)
- ✅ localStorage persistence (survives browser restart)
- ✅ Search with live filtering
- ✅ Recent views section (last 7 days, top 5)
- ✅ Usage tracking (usageCount, lastUsed)
- ✅ Split button (Update View | Save New)
- ✅ Column validation with graceful degradation
- ✅ Keyboard navigation (Arrow keys, Enter, Escape)
- ✅ Duplicate view with auto-naming
- ✅ 50-view storage limit enforcement
- ✅ Tailwind CSS styling (scoped to package)

---

## Technical Architecture

### Data Flow

```
┌─────────────────────────────────────────────────────┐
│ 1. User Interaction                                 │
│    - NL Query → AI Config → Table Update            │
│    - Manual table adjustments (filters, sort, cols) │
└──────────────────┬──────────────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────────────┐
│ 2. Capture Current State                            │
│    - Read TableKit state API                        │
│    - Construct SavedView object                     │
│    - Add metadata (timestamps, usageCount = 0)      │
└──────────────────┬──────────────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────────────┐
│ 3. Save to TanStack DB                              │
│    - savedViewsCollection.add(view)                 │
│    - IndexedDB persistence (automatic)              │
│    - Reactive store updates (automatic)             │
└──────────────────┬──────────────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────────────┐
│ 4. View Dropdown Updates                            │
│    - Svelte store reactivity triggers UI update     │
│    - New view appears in dropdown                   │
└─────────────────────────────────────────────────────┘

LOAD FLOW:

┌─────────────────────────────────────────────────────┐
│ 1. User Selects View                                │
│    - Click view in dropdown                         │
│    - Load full SavedView from DB                    │
└──────────────────┬──────────────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────────────┐
│ 2. Update Metadata                                  │
│    - Increment usageCount                           │
│    - Update lastUsed timestamp                      │
│    - Save changes to DB                             │
└──────────────────┬──────────────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────────────┐
│ 3. Apply Config to TableKit                         │
│    - Set filters via TableKit API                   │
│    - Set sort via TableKit API                      │
│    - Set column visibility via TableKit API         │
│    - Set column order via TableKit API              │
│    - Set column widths via TableKit API             │
└──────────────────┬──────────────────────────────────┘
                   │
                   ▼
┌─────────────────────────────────────────────────────┐
│ 4. Table Renders with Config                        │
│    - TanStack Table reactivity updates display      │
│    - User sees configured view                      │
└─────────────────────────────────────────────────────┘
```

### State Management

**Svelte Stores**:

```typescript
// frontend/src/lib/stores/saved-views.ts

import { writable, derived } from 'svelte/store'
import { getSavedViewsCollection } from '$lib/db/index.client'
import type { SavedView } from '$lib/components/table-views/types'

// Active view tracking
export const activeViewId = writable<string | null>(null)
export const activeViewModified = writable<boolean>(false)

// All saved views (reactive TanStack DB query)
export const savedViews = derived(
  [],
  ($_, set) => {
    getSavedViewsCollection().then(col => {
      // Subscribe to collection changes
      const unsubscribe = col.subscribe(views => {
        set(Array.from(views.values()))
      })
      return unsubscribe
    })
  },
  [] as SavedView[]
)

// Recent views (last 7 days, top 5)
export const recentViews = derived(
  savedViews,
  $views => {
    const sevenDaysAgo = Date.now() - (7 * 24 * 60 * 60 * 1000)
    return $views
      .filter(v => v.lastUsed >= sevenDaysAgo)
      .sort((a, b) => b.lastUsed - a.lastUsed)
      .slice(0, 5)
  }
)

// Active view (full object)
export const activeView = derived(
  [savedViews, activeViewId],
  ([$views, $id]) => {
    return $id ? $views.find(v => v.id === $id) : null
  }
)

// View actions
export const viewActions = {
  async save(view: Omit<SavedView, 'id' | 'createdAt' | 'updatedAt' | 'usageCount' | 'lastUsed'>) {
    const col = await getSavedViewsCollection()
    const newView: SavedView = {
      ...view,
      id: crypto.randomUUID(),
      createdAt: Date.now(),
      updatedAt: Date.now(),
      usageCount: 0,
      lastUsed: Date.now()
    }
    col.add(newView)
    return newView
  },

  async load(id: string) {
    const col = await getSavedViewsCollection()
    const view = col.get(id)
    if (view) {
      // Update usage stats
      col.update(id, {
        ...view,
        usageCount: view.usageCount + 1,
        lastUsed: Date.now()
      })
      activeViewId.set(id)
      activeViewModified.set(false)
    }
    return view
  },

  async update(id: string, updates: Partial<SavedView>) {
    const col = await getSavedViewsCollection()
    const view = col.get(id)
    if (view) {
      col.update(id, {
        ...view,
        ...updates,
        updatedAt: Date.now()
      })
      activeViewModified.set(false)
    }
  },

  async delete(id: string) {
    const col = await getSavedViewsCollection()
    col.delete(id)
    if (activeViewId === id) {
      activeViewId.set(null)
    }
  },

  markModified() {
    activeViewModified.set(true)
  },

  clearActive() {
    activeViewId.set(null)
    activeViewModified.set(false)
  }
}
```

### Storage Layer (TanStack DB)

**Why TanStack DB?**
- ✅ Already in use (consistent with app architecture)
- ✅ Reactive by default (Svelte integration is trivial)
- ✅ IndexedDB under hood (async, non-blocking, 50MB+)
- ✅ Local-only support perfect for anonymous users
- ✅ Migration path to backend sync via ElectricSQL

**Collection Setup**:

```typescript
// frontend/src/lib/db/index.client.ts (add to existing file)

let savedViewsCol: Collection<SavedView, string> | null = null

async function ensureSavedViewsCollection() {
  if (!browser) {
    throw new Error('TanStack DB collections can only be initialized in the browser')
  }

  if (savedViewsCol) return

  const { createCollection, localStorageCollectionOptions } = await import('@tanstack/db')

  savedViewsCol = createCollection(
    localStorageCollectionOptions<SavedView, string>({
      storageKey: 'ehs-enforcement-saved-views',
      getKey: (item) => item.id,
    })
  )
}

export async function getSavedViewsCollection(): Promise<Collection<SavedView, string>> {
  await ensureSavedViewsCollection()
  return savedViewsCol!
}
```

**TanStack DB Benefits for Views**:
- **Reactive queries**: `collection.subscribe()` auto-updates Svelte stores
- **Optimistic updates**: Changes reflected immediately in UI
- **Persistence**: IndexedDB (survives page refresh, browser restart)
- **Offline-first**: Works without network (perfect for anon users)
- **Query capabilities**: Can order by `lastUsed`, filter by date ranges, etc.
- **Future-proof**: Can add ElectricSQL sync for multi-device support

### Integration with TableKit

**Capturing Current State**:

```typescript
// Get current table state from TableKit instance
function captureTableState(table: Table<any>): SavedView['config'] {
  return {
    filters: table.getState().columnFilters.map(f => ({
      columnId: f.id,
      operator: f.operator || 'equals',
      value: f.value
    })),
    sort: table.getState().sorting[0] || null,
    columns: table.getVisibleColumns().map(c => c.id),
    columnOrder: table.getAllColumns().map(c => c.id),
    columnWidths: table.getAllColumns().reduce((acc, col) => {
      acc[col.id] = col.getSize()
      return acc
    }, {} as Record<string, number>),
    pageSize: table.getState().pagination.pageSize,
    grouping: table.getState().grouping
  }
}
```

**Applying Saved Config**:

```typescript
// Apply saved config to TableKit instance
function applyTableConfig(table: Table<any>, config: SavedView['config']) {
  // Set filters
  table.setColumnFilters(config.filters.map(f => ({
    id: f.columnId,
    value: f.value,
    operator: f.operator
  })))

  // Set sort
  if (config.sort) {
    table.setSorting([{
      id: config.sort.columnId,
      desc: config.sort.direction === 'desc'
    }])
  }

  // Set column visibility
  const visibilityMap = table.getAllColumns().reduce((acc, col) => {
    acc[col.id] = config.columns.includes(col.id)
    return acc
  }, {} as Record<string, boolean>)
  table.setColumnVisibility(visibilityMap)

  // Set column order
  table.setColumnOrder(config.columnOrder)

  // Set column widths (if TableKit supports this)
  config.columnOrder.forEach(colId => {
    const col = table.getColumn(colId)
    if (col && config.columnWidths[colId]) {
      col.setSize(config.columnWidths[colId])
    }
  })

  // Set page size
  table.setPageSize(config.pageSize)

  // Set grouping
  if (config.grouping) {
    table.setGrouping(config.grouping)
  }
}
```

---

## Migration Path: Backend Storage (Future Phase 5)

**When to migrate?**
- Multi-device sync needed (views across desktop/mobile)
- Team collaboration (shared views)
- Storage limits hit frequently (>50 views per user)

**Backend Schema** (PostgreSQL + Ash):

```elixir
# lib/ehs_enforcement/user_preferences/saved_view.ex

defmodule EhsEnforcement.UserPreferences.SavedView do
  use Ash.Resource,
    domain: EhsEnforcement.UserPreferences,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "saved_views"
    repo EhsEnforcement.Repo
  end

  attributes do
    uuid_primary_key :id

    attribute :name, :string, allow_nil?: false
    attribute :description, :string
    attribute :config, :map, allow_nil?: false  # JSONB column
    attribute :original_query, :string
    attribute :usage_count, :integer, default: 0
    attribute :last_used, :utc_datetime_usec
    attribute :is_public, :boolean, default: false

    create_timestamp :created_at
    update_timestamp :updated_at
  end

  relationships do
    belongs_to :user, EhsEnforcement.Accounts.User
  end

  actions do
    defaults [:create, :read, :update, :destroy]
  end
end
```

**ElectricSQL Sync**:
- TanStack DB collection can sync to PostgreSQL via ElectricSQL
- Offline changes queued and synced when online
- Conflict resolution: Last write wins (based on `updatedAt`)

**Migration Steps**:
1. Add `saved_views` table to PostgreSQL
2. Create Ash resource and actions
3. Add ElectricSQL shape for `saved_views`
4. Update TanStack DB collection to sync with backend
5. Migrate existing localStorage views to backend (one-time sync)
6. Add authentication (views belong to users)
7. Add sharing features (`isPublic` flag, team permissions)

---

## Open Questions & Future Considerations

### 1. Default View
**Question**: Should there be a "default view" that loads on `/data` page?

**Options**:
- A) No default - always start with blank table
- B) Load last-used view automatically
- C) User can pin a view as default

**Recommendation**: **Option A** for Phase 1 (simplest). User can bookmark `/data?view=uuid-123` for quick access. Add "Set as default" in Phase 4.3.

### 2. View Hotkeys
**Question**: Should users have keyboard shortcuts for views (1-9 for first 9 views)?

**Recommendation**: Yes, but Phase 4.4 (polish). Nice power-user feature, not critical for MVP.

### 3. View Thumbnails
**Question**: Show mini preview/thumbnail of table in dropdown?

**Recommendation**: Low priority. Expensive to render, unclear value. Consider after usage data shows people have >20 views.

### 4. Duplicate View
**Question**: Quick way to duplicate view and modify?

**Recommendation**: Yes, Phase 4.3. Useful pattern: "Start from this view, tweak for new use case."

**Implementation**: Right-click menu → "Duplicate" → New view with name "Copy of [Original Name]"

### 5. View Categories/Tags
**Question**: Allow users to organize views with tags (e.g., "HSE", "2024", "High-value")?

**Recommendation**: Phase 5 (backend storage). Adds complexity to localStorage version. Better suited for backend with proper indexing.

### 6. View History/Versioning
**Question**: Keep history of view changes (audit trail)?

**Recommendation**: Phase 6. Enterprise feature. Requires backend storage and significant UI for browsing history.

---

## Success Metrics

**Adoption Metrics**:
- % of users who save at least one view
- Time to first saved view (after account creation)
- % of sessions that use saved views

**Utility Metrics**:
- Average views per active user
- Median view reuse count (loads / unique views)
- % of views with >5 uses (indicates high value)

**Engagement Metrics**:
- % of sessions starting with loaded view (vs fresh query)
- Average time saved per view load (vs manual config)
- View modification rate (loaded view → modified → updated)

**Targets** (6 months post-launch):
- **Adoption**: >40% of active users save ≥1 view
- **Utility**: Avg 5-8 views per user
- **Reuse**: >60% of views have ≥3 loads
- **Stickiness**: >30% of sessions start with saved view

---

## Conclusion

Saved Views transforms the enforcement data table from a disposable query tool into a personalized analysis workspace. Key design decisions:

1. **Simplified data model**: Single config (no AI/user separation) for clarity
2. **TanStack DB storage**: Leverages existing infrastructure, reactive, local-first
3. **In-app first, package later**: Validate with real usage before committing to public API
4. **Progressive enhancement**: Core functionality (Phase 4.1) delivers value quickly, polish adds delight

**Implementation Roadmap**:
- **Phase 4.1** ✅ Complete: Basic save/load
- **Phase 4.2** ✅ Complete: View management (rename, search, sort)
- **Phase 4.3** ✅ Complete: Advanced features (update vs save new, keyboard nav)
- **Phase 4.4** ✅ Complete: Package extraction to npm
  - `svelte-table-views-tanstack@0.1.2` (published)
  - `@shotleybuilder/svelte-table-kit@0.6.0` (published)
- **Phase 5** (Future): Backend storage + ElectricSQL sync
- **Phase 6** (Future): Team collaboration, versioning, public views

**Status**: ✅ **All planned phases complete!** Feature is production-ready and published to npm.

---

*Design document created: 2025-11-22*
*Last updated: 2025-11-23 - Phase 4.4 Complete (Package Extraction)*
