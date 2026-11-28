---
session: ElectricSQL usage analysis
status: closed
opened: 2026-01-04
closed: 2026-01-04
outcome: success
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# ElectricSQL Usage Analysis

**Session Date**: 2026-01-04
**Status**: Research Complete

---

## Executive Summary

ElectricSQL is the core technology enabling **local-first, offline-capable** data synchronization in this application. It syncs PostgreSQL data to the browser via HTTP Shape API, where it's stored in IndexedDB and made available through TanStack DB collections and Svelte stores.

**Key Finding**: The `/data` route does NOT use ElectricSQL - it fetches from a Phoenix API instead. This is intentional due to its role as a unified query interface with AI-driven natural language filtering.

---

## Architecture Overview

```
PostgreSQL (Source of Truth)
    │
    │ Logical Replication (WAL)
    ▼
ElectricSQL Sync Service (port 3001)
    │
    │ HTTP Shape API (/v1/shape)
    ▼
Browser Client
    ├── ShapeStream (real-time sync)
    ├── TanStack DB Collections (IndexedDB persistence)
    ├── Svelte Stores (reactive state)
    └── TanStack Query (caching layer)
```

---

## Routes Using ElectricSQL Sync

### 1. `/cases` - Hybrid Progressive Sync ✅

**Sync File**: `frontend/src/lib/electric/sync-cases.ts`

**Strategy**: Two-phase sync for optimal UX with large datasets (~2-7k records)
- **Phase 1**: Sync recent cases (last 3 years) immediately - users can interact in 1-2 seconds
- **Phase 2**: Sync historical cases in background for full offline capability

**Implementation Details**:
- Uses `ShapeStream` with WHERE clause filtering
- Batched message processing with `requestIdleCallback` to prevent browser freeze
- Progress tracking via `casesSyncProgress` Svelte store
- Numeric field conversion (ElectricSQL returns strings for numeric types)

**Why Progressive Sync?**: The cases dataset (~6,288 records in production) is small enough for full sync but benefits from showing recent data quickly.

---

### 2. `/notices` - Query-Based On-Demand Caching ✅

**Sync File**: `frontend/src/lib/electric/sync-notices.ts`

**Strategy**: Changes-only stream + search-triggered subset sync (~40k records)
- Baseline: 100 recent notices for quick initial load
- Search triggers sync of matching results
- Cached searches available offline

**Why Query-Based?**: The notices dataset (~40,000 records) is too large for instant full sync. Users typically search rather than browse all records.

---

### 3. `/offenders` - Full Baseline Sync ✅

**Sync File**: `frontend/src/lib/electric/sync-offenders.ts`

**Strategy**: Full sync of all offenders on page load (~10k+ records)
- All offenders synced as baseline
- Search operates on locally cached data
- Full offline capability

---

### 4. `/legislation` - Full Baseline Sync ✅

**Sync File**: `frontend/src/lib/electric/sync-legislation.ts`

**Strategy**: Full sync of all legislation records
- All legislation synced on page load
- Enables offline browsing of regulatory framework

---

### 5. `/agencies` - Full Sync ✅

**Sync File**: `frontend/src/lib/electric/sync-agencies.ts` (via main `sync.ts`)

**Strategy**: Full sync (small dataset, ~4 agencies)
- Synced as part of general sync
- Used across multiple pages for agency metadata

---

### 6. `/reports` - Indirect via Cases Sync ✅

**Data Source**: Uses `useCasesQuery()` which reads from ElectricSQL-synced data

**Strategy**: Piggybacks on cases sync
- Aggregations computed client-side from synced cases
- Charts generated from local data
- Full offline capability for reports

---

### 7. Admin Routes Using Sync

| Route | Sync Strategy |
|-------|---------------|
| `/admin/agencies` | ElectricSQL via `syncAgencies()` |
| `/admin/scrape-sessions` | ElectricSQL via `syncScrapeSessions()` |
| `/admin/scrape-sessions-design` | ElectricSQL via `syncScrapeSessions()` |

---

## Routes NOT Using ElectricSQL

### 1. `/data` - Phoenix API (Unified Data) ❌

**Data Source**: `frontend/src/lib/query/unified.ts` → `${PUBLIC_API_URL}/api/unified-data`

**Why NOT ElectricSQL?**

This is the **prompt-driven homepage** destination - users type natural language queries and get filtered results. The design decision was intentional:

1. **AI-Driven Filtering**: The NL Query system translates natural language to filters server-side. The `/data` route receives pre-configured filter states from the AI.

2. **Unified View**: Combines Cases AND Notices into a single table view. ElectricSQL syncs tables individually, so a unified view would require:
   - Syncing both tables locally
   - Client-side JOIN logic
   - Complex column mapping

3. **Server-Side Relationships**: The unified API endpoint loads Ash relationships (`:agency`, `:offender`) at query time. ElectricSQL doesn't natively handle Ash relationship loading.

4. **Dynamic Query Parameters**: The unified API supports server-side filtering, sorting, and pagination that can be dynamically configured by the AI system.

**Trade-off**: 
- ❌ No offline capability for `/data`
- ✅ Simpler AI integration
- ✅ Server-side relationship loading
- ✅ Unified Cases + Notices view

**Potential Future Enhancement**: Could implement a hybrid approach where ElectricSQL syncs both cases and notices, and client-side logic merges them into a unified view.

---

### 2. `/dashboard` - Phoenix API ❌

**Data Source**: `frontend/src/lib/query/dashboard.ts` → `${PUBLIC_API_URL}/api/public/dashboard/stats`

**Why NOT ElectricSQL?**

1. **Aggregated Statistics**: Dashboard shows computed stats (totals, sums, counts) that are more efficient to compute server-side than to sync raw data and aggregate client-side.

2. **Time-Period Filtering**: Stats are filtered by week/month/year - server-side aggregation is more appropriate.

3. **Agency Stats**: Cross-table aggregations (case counts per agency) computed in Phoenix/Ash.

**Trade-off**:
- ❌ No offline capability for dashboard
- ✅ Efficient aggregations
- ✅ Reduced client-side computation
- ✅ Fresh data on each load

---

### 3. Admin CRUD Routes - Phoenix API ❌

These routes use Phoenix API for mutations but may read from ElectricSQL:

| Route | Read | Write |
|-------|------|-------|
| `/admin/cases/[id]/edit` | API | API |
| `/admin/notices/[id]/edit` | API | API |
| `/admin/offenders/[id]/edit` | API | API |
| `/admin/agencies/new` | N/A | API |
| `/admin/agencies/[id]/edit` | API | API |
| `/admin/config/*` | API | API |
| `/admin/duplicates` | API | API |
| `/admin/offenders/reviews` | API | API |

**Why NOT ElectricSQL for Writes?**

ElectricSQL v1.0 is **read-only** for most use cases. Writes go through Phoenix API which:
1. Uses Ash Framework for validation and authorization
2. Writes to PostgreSQL
3. Changes propagate via ElectricSQL to other clients

---

## Sync Strategy Comparison

| Route | Strategy | Dataset Size | Initial Load | Full Offline | Reason |
|-------|----------|--------------|--------------|--------------|--------|
| `/cases` | Hybrid Progressive | ~6k | 1-2s (recent) | ✅ Yes | Browse-heavy, full history needed |
| `/notices` | Query-Based | ~40k | <2s (100) | ⚠️ Partial | Too large, search-driven workflow |
| `/offenders` | Full Baseline | ~10k+ | 2-5s | ✅ Yes | Search on local data |
| `/legislation` | Full Baseline | ~200 | <1s | ✅ Yes | Small dataset, reference data |
| `/agencies` | Full Sync | ~4 | <1s | ✅ Yes | Tiny dataset, used everywhere |
| `/data` | API Fetch | N/A | Network | ❌ No | AI query interface, unified view |
| `/dashboard` | API Fetch | N/A | Network | ❌ No | Aggregated stats |
| `/reports` | Via Cases | ~6k | Via cases | ✅ Yes | Client-side aggregations |

---

## Key Technical Decisions

### 1. ElectricSQL Message Format (v1.0)

```typescript
// Control messages (skip these)
if (msg.headers?.control) return

// Data messages
const operation = msg.headers?.operation // 'insert' | 'update' | 'delete'
const data = msg.value // Row data
```

### 2. Batched Processing (Performance Fix)

Large syncs were freezing the browser. Solution implemented in `sync-cases.ts`:

```typescript
// Buffer messages
messageBatches[phase].push(msg)

// Process in chunks with requestIdleCallback
const CHUNK_SIZE = 50
for (let i = 0; i < messages.length; i += CHUNK_SIZE) {
  await new Promise((resolve) => {
    requestIdleCallback(() => {
      // Process chunk
      resolve()
    })
  })
}
```

### 3. Numeric Type Conversion

ElectricSQL returns numeric columns as strings. Explicit conversion required:

```typescript
if (data.offence_fine !== null) {
  data.offence_fine = parseFloat(data.offence_fine) || null
}
```

### 4. Progressive Sync Pattern

For datasets >5k records, use two-phase sync:

```typescript
// Phase 1: Recent data (priority)
ShapeStream({ where: `date >= '${threeYearsAgo}'` })

// Phase 2: Historical data (background)
setTimeout(() => {
  ShapeStream({ where: `date < '${threeYearsAgo}'` })
}, 2000)
```

---

## Configuration

### Environment Variables

```bash
# ElectricSQL service URL
PUBLIC_ELECTRIC_URL=http://localhost:3001

# Phoenix API URL (for non-sync routes)
PUBLIC_API_URL=http://localhost:4002
```

### Docker Compose (ElectricSQL Service)

```yaml
electric:
  image: electricsql/electric:latest
  environment:
    DATABASE_URL: postgresql://postgres:postgres@postgres:5432/sertantai_enforcement_dev
    HTTP_PORT: 3000
    ELECTRIC_INSECURE: "true"  # Dev only
  ports:
    - "3001:3000"
```

### PostgreSQL Requirements

```yaml
# Logical replication enabled
command:
  - "postgres"
  - "-c"
  - "wal_level=logical"
  - "-c"
  - "max_replication_slots=10"
  - "-c"
  - "max_wal_senders=10"
```

---

## Session Documentation References

| Session | Topic |
|---------|-------|
| `z2025-11-15-local-first-migration-plan.md` | Original architecture design, ElectricSQL + TanStack DB integration plan |
| `z2025-11-15-implement-tanstack-db.md` | TanStack DB collections, SSR issues, query patterns |
| `z2025-11-16-agency-crud-local-first.md` | First CRUD implementation, ElectricSQL v1.0 message format discovery |
| `PUBLIC_SYNC.md` | Detailed sync strategy research, tiered approach design |
| `z2025-11-22-prompt-driven-homepage.md` | Why `/data` uses API instead of ElectricSQL |

---

## Recommendations

### If Adding New Routes

1. **Small Dataset (<1k records)**: Full sync, immediate load
2. **Medium Dataset (1k-10k records)**: Hybrid progressive sync
3. **Large Dataset (>10k records)**: Query-based on-demand caching
4. **Aggregated/Computed Data**: Phoenix API (not sync)
5. **Multi-Table Joins**: Phoenix API (not sync) - ElectricSQL syncs tables individually

### Potential Improvements

1. **Unified View with ElectricSQL**: Sync both cases and notices, merge client-side for offline `/data` capability

2. **Dashboard Offline**: Cache aggregated stats in IndexedDB, refresh when online

3. **Optimistic Writes**: Use TanStack mutations with rollback for admin CRUD instead of API-only writes

---

## Conclusion

ElectricSQL provides the local-first foundation for the public data views (`/cases`, `/notices`, `/offenders`, `/legislation`), enabling sub-millisecond queries and offline capability. The `/data` route intentionally uses Phoenix API to support the AI-driven natural language query system and unified Cases+Notices view. This hybrid approach balances offline capability with advanced querying features.
