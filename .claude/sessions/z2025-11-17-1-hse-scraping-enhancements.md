---
session: HSE Notice Scraping - Enhancements & Advanced Features
status: closed
opened: 2025-11-17
closed: 2025-11-17
outcome: partial
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# HSE Notice Scraping - Enhancements & Advanced Features

**Session Start**: 2025-11-17 08:06 UTC
**Previous Session**: 2025-11-16-2201-hse-notice-scraping-local-first.md
**Status**: Core functionality complete ✅ - This session focuses on enhancements

---

## 🎯 Session Context

**What's Complete**:
- ✅ Backend API with batch processing (4-phase workflow)
- ✅ Real-time SSE event streaming
- ✅ Frontend scraping UI with live progress tracking
- ✅ Recent records display (last 20)
- ✅ Manual testing successful - no issues encountered

**What This Session Addresses**:
This session documents **optional enhancements** that extend beyond the current MVP functionality. These features improve user experience, data persistence, and operational robustness but are **not required** for the core scraping workflow.

---

## 📋 Deferred Features (From Previous Session)

### 1. Session History & Persistence (ElectricSQL Integration)

**Current State**:
- Scraping sessions are created in PostgreSQL but **not synced to frontend**
- No way to browse past scraping runs from the UI
- Session data exists in backend DB but is **invisible to users**

**Why It Matters**:
- **Audit Trail**: Historical record of all scraping activity (who, when, how many)
- **Oban Integration**: Automated scraping jobs need to be visible in session history
- **Debugging**: When auto-scraping fails, need to review past sessions
- **Analytics**: Track scraping patterns, success rates, performance over time

**Implementation Requirements**:
1. **ElectricSQL Sync**: Configure `scrape_sessions` table for client replication
2. **TanStack DB Schema**: Define local schema for session data
3. **Session History Page**: New route `/admin/scrape/history`
4. **Query Hooks**: TanStack Query to read from local DB
5. **Filtering**: Search by date range, agency, status
6. **Pagination**: Handle 100s of sessions efficiently

**Why Deferred**:
- Requires ElectricSQL v1.0 table configuration (not yet set up for scraping tables)
- Adds complexity to the MVP which is working well with transient state
- Can be added as a separate feature without disrupting current workflow

**Estimated Effort**: 3-4 hours

---

### 2. Full Results Table (Detailed Record Display)

**Current State**:
- Recent Records component shows **last 20 records** only
- Simple display: Offender name, notice type, regulator ID
- No ability to see **all processed records** from a session

**Why It Matters**:
- **Verification**: User wants to verify all 100+ records were processed correctly
- **Export**: Need complete results for downstream processing
- **Comparison**: Compare current run with historical data
- **Debugging**: Identify specific records that failed or had issues

**Implementation Requirements**:
1. **State Management**: Store ALL processed records (not just last 20)
   - Challenge: 100 records × 10 fields = memory management needed
   - Solution: Virtualized scrolling or pagination
2. **7-Column Table**: Match LiveView layout
   - Columns: ID, Offender, Notice Type, Date, Location, Status, Actions
3. **Sorting**: Click column headers to sort by field
4. **Filtering**: Search/filter within results
5. **Export**: CSV download button

**Why Deferred**:
- Recent Records (last 20) is sufficient for live monitoring during scraping
- Full table adds UI complexity without immediate user need
- Can be added once session persistence is in place (load from DB, not memory)

**Estimated Effort**: 2-3 hours

---

### 3. Enhanced Error Handling UI

**Current State**:
- Errors are **counted** (`errorsCount` in stats)
- Error array is tracked but **not displayed** (no error tab)
- No way to see **what went wrong** during scraping

**Why It Matters**:
- **Troubleshooting**: When 5 records fail out of 100, need to know which ones
- **Retry Logic**: Can't retry failed records if you don't know which failed
- **Root Cause**: Is it a specific page? Specific notice type? Network issue?
- **Alert Users**: Should user be notified of partial failures?

**Implementation Requirements**:
1. **Error Tab in RecentRecords Component**:
   - Currently has `errors` array but no tab switching implemented
   - Add clickable tabs: "Records" | "Errors"
   - Show last 20 errors with details
2. **Error Details Display**:
   - Which record failed (regulator_id, offender_name)
   - Error message from backend
   - Timestamp of failure
   - Phase where it failed (scraping, processing, saving)
3. **Retry Button** (Advanced):
   - Click to retry a specific failed record
   - Requires backend `/api/scraping/retry/:regulator_id` endpoint

**Why Deferred**:
- Current error logging in console is sufficient for development
- Production scraping has been reliable (no errors in testing)
- Retry logic requires backend changes (not just frontend)

**Estimated Effort**: 1-2 hours (basic error tab), 3-4 hours (with retry)

---

### 4. Resume/Retry Failed Sessions

**Current State**:
- If scraping **stops mid-session** (network issue, crash), **no way to resume**
- User must **start from scratch** (re-scrape all pages, waste time)
- No detection of incomplete sessions

**Why It Matters**:
- **Reliability**: Network failures happen, app shouldn't force full restart
- **Efficiency**: If 80/100 pages scraped, only need to scrape remaining 20
- **User Experience**: Frustration when 30-minute job fails at 90% and must restart

**Implementation Requirements**:
1. **Progress Persistence**:
   - Save `current_page` and `records_processed` to database
   - Update session record after each page completes
2. **Resume Detection**:
   - On page load, check for sessions with `status: running` or `status: failed`
   - Show banner: "Previous session was interrupted. Resume from page 42?"
3. **Resume Logic**:
   - Call `/api/scraping/resume/:session_id` endpoint
   - Backend reads last `current_page`, resumes from `current_page + 1`
   - SSE reconnects to existing session
4. **Idempotency**:
   - Ensure resuming doesn't create duplicate records
   - Skip pages already processed

**Why Deferred**:
- Requires database updates during scraping (currently sessions are updated only at completion)
- Adds complexity to coordinator (state machine for resume)
- MVP has been reliable, no failures encountered in testing
- Oban jobs will handle retries at the job level, not session level

**Estimated Effort**: 4-6 hours (backend + frontend)

---

### 5. Stop Confirmation Dialog

**Current State**:
- "Stop Scraping" button **immediately cancels** the session
- No confirmation, no undo
- Easy to **accidentally click** and lose progress

**Why It Matters**:
- **Prevent Accidents**: User might click "Stop" by mistake
- **Data Loss**: If 90 records processed but not yet saved, clicking Stop loses them
- **User Intent**: Confirm user really wants to cancel a long-running job

**Implementation Requirements**:
1. **Confirmation Modal**:
   - Show dialog: "Are you sure you want to stop scraping? X records have been processed."
   - Buttons: "Yes, Stop" | "No, Continue"
2. **Graceful Shutdown**:
   - Backend should **finish current record** before stopping (not interrupt mid-record)
   - Save partial progress to database before stopping
3. **Alternative: Pause Instead of Stop**:
   - "Pause" button to temporarily halt scraping
   - "Resume" button to continue from where it left off

**Why Deferred**:
- Current "Stop" button is intentionally placed (less likely to be clicked accidentally)
- Testing hasn't shown accidental stops being an issue
- Can be added quickly if users request it

**Estimated Effort**: 30 minutes (basic confirmation), 2 hours (with graceful shutdown)

---

### 6. Advanced SSE Reconnection Logic

**Current State**:
- EventSource has **built-in auto-reconnect** (browser feature)
- If connection drops, browser **automatically retries**
- But: No UI feedback that reconnection is happening

**Why It Matters**:
- **Transparency**: User doesn't know if progress updates stopped due to network issue or scraping issue
- **Lost Events**: If reconnection takes 10 seconds, user misses 10 seconds of progress updates
- **Stale State**: UI might show "Processing 45/100" but backend is actually at "Processing 60/100"

**Implementation Requirements**:
1. **Connection Status Indicator**:
   - Show badge: "Connected" (green) | "Reconnecting..." (yellow) | "Disconnected" (red)
   - Use SSE store's `connected` state
2. **Missed Events Recovery**:
   - On reconnect, fetch `/api/scraping/sessions/:id` to get current state
   - Update UI with latest progress (catch up on missed events)
3. **Heartbeat Detection**:
   - If no events received for 60 seconds, show "No updates received" warning
   - Current keepalive pings (30 seconds) help but aren't reflected in UI

**Why Deferred**:
- EventSource auto-reconnect is working well in testing
- Scraping sessions are fast (< 5 minutes), connection issues are rare
- If connection drops, user can refresh page and check session status

**Estimated Effort**: 1-2 hours

---

### 7. Performance Optimization

**Current State**:
- Scraping is **rate-limited by design** (respectful scraping, 1-2 seconds per page)
- SSE events trigger React re-renders on every progress update
- 100 records = 100 `record_processed` events = 100 UI updates

**Potential Optimizations**:
1. **Batch UI Updates**:
   - Instead of re-rendering on every `record_processed` event, batch 10 records
   - Use `requestAnimationFrame` to throttle re-renders
   - Reduces CPU usage, smoother UI
2. **Virtual Scrolling** (if full results table implemented):
   - Only render visible rows in table (e.g., 20 visible, 100 total)
   - Libraries: `@tanstack/react-virtual`, `react-window`
3. **Memoization**:
   - Use `$: computed` in Svelte to avoid unnecessary recalculations
   - Memoize progress percentage calculations

**Why Deferred**:
- **Current performance is excellent** - no lag observed in testing
- 100 UI updates over 2-3 minutes is not noticeable
- Premature optimization without user complaints
- Only optimize if users report slowness

**Estimated Effort**: 2-3 hours (if needed)

---

## 🚀 Recommended Priority Order (If Implementing)

If you decide to implement these enhancements, here's the suggested order:

### Priority 1: Session History (High Value, Foundational)
**Why First**: Enables all other features (resume, analytics, debugging)
**Effort**: 3-4 hours
**Dependencies**: ElectricSQL table setup

### Priority 2: Enhanced Error Handling (User-Facing)
**Why Second**: Improves troubleshooting without major architecture changes
**Effort**: 1-2 hours
**Dependencies**: None

### Priority 3: Stop Confirmation Dialog (Quick Win)
**Why Third**: Easy to add, prevents user frustration
**Effort**: 30 minutes
**Dependencies**: None

### Priority 4: Full Results Table (Nice to Have)
**Why Fourth**: Only useful once session persistence is in place
**Effort**: 2-3 hours
**Dependencies**: Session History (Priority 1)

### Priority 5: Resume/Retry (Complex, Lower ROI)
**Why Later**: High effort, low frequency of need
**Effort**: 4-6 hours
**Dependencies**: Session History (Priority 1)

### Priority 6: Advanced SSE Reconnection (Polish)
**Why Last**: Current solution works well
**Effort**: 1-2 hours
**Dependencies**: None

### Priority 7: Performance Optimization (As Needed)
**Why Last**: Only if users report issues
**Effort**: 2-3 hours
**Dependencies**: None

---

## 📊 Effort Summary

| Feature | Effort | Value | Priority |
|---------|--------|-------|----------|
| Session History | 3-4 hrs | High | 1 |
| Enhanced Errors | 1-2 hrs | Medium | 2 |
| Stop Confirmation | 30 min | Low | 3 |
| Full Results Table | 2-3 hrs | Medium | 4 |
| Resume/Retry | 4-6 hrs | Medium | 5 |
| SSE Reconnection | 1-2 hrs | Low | 6 |
| Performance Opt | 2-3 hrs | Low | 7 |
| **TOTAL** | **14-22 hrs** | | |

---

## ✅ Current Status

**MVP is Production-Ready**:
- Core scraping workflow: **COMPLETE**
- Real-time progress: **WORKING**
- Error handling: **SUFFICIENT**
- User testing: **SUCCESSFUL**

**Priority 1 Implementation (Session History) - COMPLETE** ✅:

**Frontend Implementation**:
- ✅ TanStack DB schema added (`ScrapeSession` interface with all 25+ fields)
- ✅ TanStack DB collection created (`getScrapeSessionsCollection` with IndexedDB persistence)
- ✅ ElectricSQL sync code implemented (`syncScrapeSessions` function in frontend)
- ✅ TanStack Query hooks created (`useScrapeSessions`, `useScrapeSession`, `useSessionStats`)
- ✅ Session history page built at `/admin/scrape-sessions` (execution view)
- ✅ Session design page built at `/admin/scrape-sessions-design` (parameters view)
- ✅ Filtering implemented (status: all/active/completed/failed, database/agency filters)
- ✅ Real-time updates via ElectricSQL (5-second refetch interval)
- ✅ Table display matching LiveView implementation (9 columns on main, 4 on design)
- ✅ Progress bars, duration calculations, status badges, action type badges

**Backend/Infrastructure**:
- ✅ ElectricSQL service added to `docker-compose.yml`
- ✅ PostgreSQL logical replication enabled (`wal_level=logical`)
- ✅ Docker network configuration added for service communication
- ✅ ElectricSQL exposed on port 3001
- ✅ Frontend `.env` already configured correctly

**Files Created/Modified**:
- `frontend/src/lib/db/schema.ts` - Added complete `ScrapeSession` interface
- `frontend/src/lib/db/index.client.ts` - Added `scrapeSessionsCol` collection
- `frontend/src/lib/electric/sync.ts` - Added `syncScrapeSessions()` function + `transformScrapeSession()` helper + added to `startSync()`
- `frontend/src/lib/query/scrapeSessions.ts` - Query hooks with filtering/stats (NEW)
- `frontend/src/routes/admin/scrape-sessions/+page.svelte` - Session history execution page (NEW)
- `frontend/src/routes/admin/scrape-sessions-design/+page.svelte` - Session design parameters page (NEW)
- `docker-compose.yml` - Added ElectricSQL service + PostgreSQL logical replication
- `CLAUDE.md` - Added Quick Start section documenting `sert-enf-start` and `sert-enf-stop` scripts

**Debugging & Fixes**:
- ✅ **Issue #1**: Sessions not displaying after reboot despite ElectricSQL returning data
- ✅ **Root Cause**: Type mismatch - ElectricSQL returns numeric fields as strings (`"cases_created": "0"`), but TypeScript interface expects numbers
- ✅ **Solution**: Added `transformScrapeSession()` function to convert string numbers to actual numbers
- ✅ **Issue #2**: Queries not running, data source mismatch
- ✅ **Root Cause**: Query was reading from TanStack DB instead of Svelte store (wrong pattern)
- ✅ **Solution**: Updated sync to populate store, rewrote queries to read from `scrapeSessionsStore` using `get()`, matching agencies pattern
- ✅ **VERIFIED WORKING**: Sessions now displaying correctly in UI (8 sessions visible)

**Next Steps**:
1. **Refresh browser** at `http://localhost:5173/admin/scrape-sessions` to pick up the fix
2. **Verify data sync** - 7 existing sessions should now appear in the table
3. **Test filtering** by status and database type
4. **Check browser console** for sync messages: `[Electric Sync] Scrape session inserted: ...`
5. **Consider next priority**: Priority 2 (Enhanced Error Handling) or Priority 3 (Stop Confirmation Dialog)

**Testing Instructions**:
```bash
# Stop current services
./scripts/development/sert-enf-stop

# Start with ElectricSQL enabled
./scripts/development/sert-enf-start

# Visit session history pages
# - Main: http://localhost:5173/admin/scrape-sessions
# - Design: http://localhost:5173/admin/scrape-sessions-design

# Check browser console for sync messages:
# [Electric Sync] Starting full sync...
# [Electric Sync] Started syncing scrape sessions
# [Electric Sync] Received X scrape session updates
```

---

**Implementation Status**:
- ✅ Priority 1 (Session History) - COMPLETE
- ✅ Priority 2 (Enhanced Error Handling) - COMPLETE
  - Tab switching between Records/Errors
  - Error details display (message, regulator_id, page, timestamp)
  - Visual distinction with red theme for errors
  - Retry button deferred (requires backend changes)
- ✅ Priority 4 (Full Results Table) - COMPLETE
  - Stores ALL processed records (no 20-record limit)
  - 4-column sortable table (index, regulator_id, offender_name, notice_type)
  - Search/filter functionality
  - CSV export with formatted download
  - Conditional display (shown only when records exist)

**Session Created**: 2025-11-17 08:06 UTC
**Session Updated**: 2025-11-17 21:45 UTC
**Previous Session**: Successfully completed HSE Notice scraping MVP with no issues
