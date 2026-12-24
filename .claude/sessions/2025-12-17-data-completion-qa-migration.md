---
session: Data Completion, QA, and Production Migration
status: closed
opened: 2025-12-17
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line.'
closed: 2026-12-24
outcome: deferred
---

> **Closed 2026-12-24** (`2026-12-24-roadmap-versioning`, #43): Superseded: the data reached prod at the cutover (2026-12-01-admin-split-cutover, 2026-12-06).

# Session: Data Completion, QA, and Production Migration

**Date:** 2025-12-17
**Status:** In Progress - Data Recovery Complete
**Goal:** Complete scraping, quality assure data, and migrate to production

---

## Overview

This session covers three major phases to prepare enforcement data for production:

1. **Part 1: Complete Scraping** - Finish any outstanding data collection
2. **Part 2: Quality Assurance** - Validate and clean the data
3. **Part 3: Production Migration** - Export dev data and import to production

---

## Current State Analysis (UPDATED after data recovery)

### Database: `sertantai_enforcement_dev`

| Table | Count | Notes |
|-------|-------|-------|
| Cases | 7,194 | After recovery from multiple volumes |
| Notices | 9,029+ | Recovered + ongoing EA scraping |
| Offenders | 29,505 | After deduplication cleanup |
| Agencies | 16 | All agencies present |
| Legislation | 2,449 | Imported from Baserow UK register |

**Latest Backup:** `/home/jason/Documents/sertantai_data/sertantai_enforcement_dev_backup_20251218_172605.dump`

### Data by Agency (after recovery)

| Agency | Cases | Notices | Status |
|--------|-------|---------|--------|
| Health and Safety Executive | 6,299 | 20 | Primary data source |
| Environment Agency | 596 | 41 | Recovered 563 from alt volume |
| Natural Resources Wales | 140 | 0 | Cases recovered |
| Office of Rail and Road | 86 | 12 | Cases + notices |
| Maritime and Coastguard Agency | 39 | 0 | Cases recovered |
| Civil Aviation Authority | 34 | 34 | Cases + notices |
| Fire and Rescue Authorities (NFCC) | 0 | 8,411 | Notices recovered |
| Scottish Environment Protection Agency | 0 | 143 | Notices recovered |

### Data Recovery Summary

Multiple Docker volumes existed with fragmented data:
- `sertantai-enforcement_postgres_data` - Current active volume (was missing notices)
- `sertantai-enforcement_postgres_dev_data` - Had 8,661 notices, now recovered
- `ehs_enforcement_ehs_postgres_data` - Had 563 EA cases, now recovered

**Recovery completed:**
1. ✅ Recovered 8,661 notices from orphaned volume
2. ✅ Recovered 563 EA cases from ehs_enforcement volume
3. ✅ Created 28 new offenders for EA cases

**Data Loss Identified:**
- Dec 4-5 EA scrape sessions show 4,160 `cases_created` but data was never persisted
- The scraper incremented counters but actual case data was lost (DB connection issue)

---

## Part 1: Complete Scraping

### Current Database State (2025-12-17 after recovery)

| Agency | Cases | Notices | Status |
|--------|-------|---------|--------|
| Health and Safety Executive | 6,299 | 20 | ✅ Cases complete, notices minimal |
| Environment Agency | 596 | 92 | ⚠️ In progress - scraping notices now |
| Fire and Rescue Authorities (NFCC) | 0 | 8,411 | ✅ Notices complete |
| Natural Resources Wales | 140 | 0 | ✅ Cases complete (notices N/A) |
| Scottish Environment Protection Agency | 0 | 143 | ✅ Notices complete |
| Office of Rail and Road | 86 | 12 | ✅ Cases complete, notices complete |
| Maritime and Coastguard Agency | 39 | 0 | ✅ Cases complete (notices N/A) |
| Civil Aviation Authority | 34 | 34 | ✅ Complete |
| Office for Product Safety and Standards | 0 | 0 | ❌ Not scraped |

### Remaining Scrape Gaps (Operationalised Agencies Only)

Based on agency audit (`z2025-12-03-agency-audit.md`):

| Priority | Agency | Gap | Action Required | Expected Records |
|----------|--------|-----|-----------------|------------------|
| **High** | EA | Notices incomplete | Currently scraping via Admin UI | ~500+ total |
| **High** | OPSS | No data scraped | Run full scrape via Admin UI | Est. 50-100 |
| **Medium** | HSE | Only 20 notices | HSE notices available but minimal scrape done | 1000s available |

### Agencies with Complete Data

These agencies are fully scraped and don't need action:

- ✅ **FRA** - 8,411 notices (full historical data)
- ✅ **SEPA** - 143 notices (all available penalties)
- ✅ **NRW** - 140 cases (news articles, ongoing)
- ✅ **CAA** - 34 cases + 34 notices (2017-2025)
- ✅ **ORR** - 86 cases + 12 notices (complete)
- ✅ **MCA** - 39 cases (2010-2019 PDFs)

### Action Items

1. [x] EA Notices - Manual scrape in progress (21 new notices added, continuing)
2. [ ] OPSS - Run full scrape via `/admin/scrape` after EA complete
3. [ ] HSE Notices - Optional: Run notice scraper if more coverage needed

---

## Part 2: Quality Assurance

### Phase 2.1: Duplicate Offender Detection

**Concern:** 29,557 offenders may contain duplicates from legacy imports and early scraping

#### Current Prevention Logic (Offender.find_or_create_offender/1)

**Multi-tier hierarchical matching strategy:**

1. **Tier 1: Name + Postcode Exact Match** (Highest Confidence)
   - Queries using `normalized_name == X AND postcode == Y`
   - Returns existing offender if found

2. **Tier 2: Name Only Exact Match** (High Confidence)
   - Fallback when Tier 1 fails
   - Queries using `normalized_name == X AND postcode IS NULL`

3. **Tier 3: Fuzzy Search** (Medium Confidence)
   - Uses pg_trgm trigram similarity matching
   - Threshold: 0.7 (70% similarity required)
   - Calls `find_best_match/2` to select best among candidates
   - Postcode matching boosts similarity score by +0.15

4. **Tier 4: Create New** (Fallback)
   - Only if all matching attempts fail
   - Handles race conditions with retry logic

**Name Normalization:**
- Lowercase, remove punctuation
- Normalize suffixes: "ltd." → "limited", "plc" variants → "plc", etc.
- Multiple spaces → single space

**Database Constraints (Ash Identities):**
- `unique_company_number` - One record per Companies House number (conditional)
- `unique_name` - One record per normalized_name when no company number

#### Agency-Specific Matching

| Agency | Strategy | Threshold |
|--------|----------|-----------|
| EA | Company reg number (authoritative), then name | 0.80 |
| HSE | Name + postcode, then fuzzy | 0.85 |
| Offender resource | Hierarchical tiers above | 0.70 |

#### Admin UI Duplicate Detection (DuplicateDetector module)

**Current capabilities:**
- ✅ Case duplicates: regulator_id + agency_id grouping
- ✅ Notice duplicates: regulator_id + agency_id OR regulator_ref_number
- ⚠️ Offender duplicates: **Exact name match only** (case-insensitive)

**Limitations of current offender detection:**
- No fuzzy matching (disabled for performance)
- No postcode consideration
- Limited to 500 offenders with 15s timeout
- Cannot detect near-duplicates created before constraints existed

#### Admin UI Actions Available

- `/api/duplicates?type=offenders` - List duplicate groups
- `DELETE /api/duplicates` with ids - Delete selected duplicates
- `sync_and_merge_duplicates` Ash action - Merge duplicates into master

#### Merge Action (Offender.sync_and_merge_duplicates)

When merging duplicates:
1. Validates against Companies House if company number present
2. Migrates all Cases from duplicates to master
3. Migrates all Notices from duplicates to master
4. Recalculates statistics (total_cases, total_notices, total_fines)
5. Merges agencies and industry_sectors arrays
6. Deletes duplicate records

#### Action Items

- [x] Run existing duplicate detection via admin API
- [x] Count exact-name duplicate groups
- [x] Review pg_trgm fuzzy search capability for near-duplicates
- [x] Identify duplicates from name variations (Ltd/Limited, &/and, etc.)
- [x] Create merge strategy for confirmed duplicates
- [ ] Consider lowering fuzzy threshold or adding secondary pass
- [x] Document which duplicates can be auto-merged vs need review

#### Known Gaps to Address

See [GitHub Issue #9](https://github.com/shotleybuilder/sertantai-enforcement/issues/9) for detailed analysis and suggested fixes.

1. **Postcode normalization inconsistent** - "M1 1AA" vs "M11AA" treated differently
2. **Fuzzy thresholds vary by agency** - No documented rationale
3. **Companies House Phase 2 incomplete** - Medium-confidence matches need review
4. **Legacy duplicates undetectable** - Created before constraints existed

---

#### Duplicate Detection Results (2025-12-17)

**Summary:**
- Total offenders: 29,559
- Unique normalized names: 29,530
- Exact duplicates: 29 (all from empty normalized_name issue)

**Issue 1: Empty normalized_name (28 offenders)**

These offenders have `name` but empty `normalized_name` - imported from EA before normalization was applied:

| Status | Count | Action Required |
|--------|-------|-----------------|
| Duplicates of existing offenders | 22 | Merge cases to master, delete duplicate |
| Unique (no duplicate exists) | 6 | Populate normalized_name only |

**Duplicate offenders requiring merge:**
- Southern Water Services Limited (20 cases)
- United Utilities Water PLC (12 cases)
- Yorkshire Water Services Limited (9 cases)
- Northumbrian Water Limited (6 cases)
- + 18 more with 1-2 cases each

**Unique offenders requiring normalized_name fix:**
- ANGLO DUTCH MEATS (UK) LIMITED
- B TAYLOR & SONS TRANSPORT LIMITED
- FCC WASTE SERVICES (UK) LIMITED
- FRANK BARNES (DARWEN) LIMITED
- PUNCH PARTNERSHIPS (PML) LIMITED
- R P & S HEYWOOD (HAULAGE) LIMITED

**Issue 2: Cross-agency duplicate (1 pair)**

| Offender 1 | Agency | Offender 2 | Agency |
|------------|--------|------------|--------|
| WITTON CHEMICAL COMPANY LTD | EA (has company reg) | Witton Chemical Company Limited | HSE |

This is a real duplicate - same company reported by different agencies. EA record has company registration number (740947), HSE doesn't.

**Fuzzy duplicates (similarity > 0.8):**
- Only 4 pairs found in sample of 1000 offenders
- All are different companies with similar names (e.g., "recycling waste management" vs "sb waste management recycling")
- No action required

**Conclusion:** Deduplication system is working well for new records. Legacy data has 23 duplicates requiring merge action.

---

#### Duplicate Cleanup Completed (2025-12-17)

**Actions Taken:**

1. **Fixed 3 unique offenders** with empty `normalized_name` (no duplicates existed):
   - B TAYLOR & SONS TRANSPORT LIMITED
   - PUNCH PARTNERSHIPS (PML) LIMITED  
   - R P & S HEYWOOD (HAULAGE) LIMITED

2. **Merged 25 duplicate offenders** - migrated 71 cases to master records, deleted duplicates

3. **Merged Witton Chemical cross-agency duplicate** - kept EA record (has company_registration_number: 740947), merged agencies array, deleted HSE record

**Results:**

| Metric | Before | After |
|--------|--------|-------|
| Total offenders | 29,559 | 29,534 |
| Empty normalized_name | 28 | 0 |
| Duplicate normalized_name groups | 2 | 0 |
| Total cases | 7,194 | 7,194 |
| Total notices | 8,661 | 9,029 |

**Note:** Notice count increased from 8,661 to 9,029 due to user's concurrent EA scraping.

**Phase 2.1 Status:** ✅ COMPLETE - All offender duplicates resolved

### Phase 2.2: Missing Offender Detection

#### Results (2025-12-17)

| Check | Count | Status |
|-------|-------|--------|
| Cases without offender_id | 0 | ✅ |
| Notices without offender_id | 0 | ✅ |
| Cases with invalid offender_id | 0 | ✅ |
| Notices with invalid offender_id | 0 | ✅ |
| Orphaned offenders (no cases/notices) | 17,845 | ⚠️ |

**All cases and notices have valid offender links.** No data integrity issues.

#### Orphaned Offenders Analysis

| Agency | Orphaned Count |
|--------|----------------|
| Health and Safety Executive | 16,786 |
| Environment Agency | 1,636 |
| No agency assigned | 660 |
| Office of Rail and Road | 47 |

**Root cause:** Offenders created during scraping but:
- Case/notice creation failed after offender was created
- Deduplication selected a different offender record
- Scraper created offender but didn't link it properly

**Recommendation:** These 17,845 orphaned offenders can be safely deleted as they have no references. However, this should be done after production migration to avoid any edge cases.

#### Action Items

- [x] Find cases/notices without offender links - None found
- [x] Verify offender_id foreign keys are valid - All valid
- [x] Check for orphaned offender records - 17,845 found
- [ ] Delete orphaned offenders (post-migration cleanup)

**Phase 2.2 Status:** ✅ COMPLETE - No integrity issues, orphans identified for cleanup

### Phase 2.3: Legislation Table Investigation

**Current State:**
- `legislation` table: 0 records
- `offences` table: 0 records (links cases/notices → legislation)

#### Root Cause Analysis

The system has a 3-table structure: `cases/notices` → `offences` → `legislation`

**The `create_case_offences` function exists and works correctly**, but:

| Import Date | HSE Cases | With `offence_breaches` | % |
|-------------|-----------|-------------------------|---|
| 2025-08-11 | 6,255 | 0 | 0% |
| 2025-11-27 | 44 | 44 | 100% |

**Finding:** The bulk import on 2025-08-11 was done **without fetching breach detail pages**. The HSE scraper requires a second HTTP request per case to fetch breach/legislation data from the breach details page.

#### Cases with `offence_breaches` by Agency

| Agency | Total Cases | With Breaches | % |
|--------|-------------|---------------|---|
| HSE | 6,299 | 44 | 0.7% |
| EA | 596 | 0 | 0% |
| NRW | 140 | 109 | 77.9% |
| ORR | 86 | 14 | 16.3% |
| MCA | 39 | 15 | 38.5% |
| CAA | 34 | 21 | 61.8% |

**Total: 203 cases have `offence_breaches` data** (2.8% of 7,194 cases)

#### Why Legislation/Offences Tables Are Empty

Even though 203 cases have `offence_breaches` data, the `legislation` and `offences` tables are empty because:

1. **Offence creation only happens during case creation** - The `create_case_offences` function is called in the `with` block of case processing
2. **If case already exists** - The case creation fails with duplicate error, and `create_case_offences` is never called
3. **Bulk imports bypassed offence creation** - Early imports may have used different code paths

#### Solution Options

**Option A: Re-scrape all cases with breach fetching enabled** (recommended)
- Pros: Gets fresh data, breach details fetched per case
- Cons: Time-consuming, may hit rate limits
- Impact: ~7,000 cases to re-scrape

**Option B: Backfill breach data for existing cases**
- Create a migration job that:
  1. Fetches breach details for each existing case
  2. Updates `offence_breaches` field
  3. Calls `create_case_offences` to populate offences/legislation
- Pros: Doesn't duplicate cases
- Cons: Requires new backfill code

**Option C: Accept current state, only new scrapes get offences**
- Pros: No action needed
- Cons: Historical data never gets legislation linking

#### Recommendation

**Option B (Backfill)** is recommended:
1. Create `BackfillBreachData` Oban worker
2. For each case without `offence_breaches`:
   - Fetch breach details from HSE/EA website
   - Update case `offence_breaches` field
   - Call `LegislationMatcher.find_or_create_from_breach` for each breach
   - Create `Offence` records linking case → legislation
3. Run as background job to avoid blocking

This preserves existing case data while adding legislation linking.

#### Legislation Creation Robustness Review (2025-12-18)

/home/jason/Desktop/sertantai-enforcement/.claude/sessions/2025-12-18-legislation-table-crud.md

#### Offences Backfill Progress Summary (2025-12-18)

**Option B was implemented** - Created backfill workers to populate offences table.

**Completed:**
- [x] Created `BackfillBreachData` Oban worker for HSE cases (`lib/ehs_enforcement/scraping/backfill/backfill_breach_data.ex`)
- [x] Created `BackfillNoticeOffences` module for EA notices (`lib/ehs_enforcement/scraping/backfill/backfill_notice_offences.ex`)
- [x] Added `backfill: 3` queue to Oban configuration
- [x] Updated HSE URLs from `/prosecutions/` to `/convictions/` (site restructure)
- [x] Added `offence_breaches` to Case `:update_from_scraping` action
- [x] Added HSE format parser for "Act Name / Section / Subsection" breach text
- [x] Ran EA notice backfill - **956 offences created** from 452 notices with `legal_section` data
- [x] Committed backfill workers (`7588ee4a`)

**Current Database State:**
| Table | Count | Notes |
|-------|-------|-------|
| Offences | 956 | All from EA notices |
| Legislation | 2,452 | +3 from backfill |
| Cases with breach data | 46 | 44 existing + 2 from HSE scrape test |

**Pending Issues (blocking HSE case backfill):**

1. **TieredMatcher race condition bug** - Returns `:race_condition_unresolved` even when legislation exists
   - The `legislation_title_normalized` column doesn't exist in schema
   - Lookup tiers fail to find existing records
   - Affects: All legislation lookups during offence creation

2. **HSE website URL changes** - Partially addressed
   - Old: `resources.hse.gov.uk/prosecutions/` (under maintenance)
   - New: `resources.hse.gov.uk/convictions/` (< 5 years)
   - History: `resources.hse.gov.uk/convictions-history/` (5-10 years)
   - Fixed default database in BackfillBreachData
   - Many existing case IDs (10000xxx format) don't exist on new site
   - Only ~2,970 cases have valid 4xxxxxx format IDs

3. **HSE 500 errors** - Some valid case IDs return HTTP 500 intermittently

#### Action Items

- [x] Decide on solution option (A, B, or C) → **Option B selected**
- [x] If Option B: Create backfill worker
- [x] Test backfill on small batch
- [x] Run full backfill for EA notices → **956 offences created**
- [x] Verify legislation and offences tables populated
- [ ] **FIX: TieredMatcher race condition / lookup bug** (blocking)
- [ ] Run HSE case backfill (blocked by TieredMatcher bug)
- [ ] Add tests for normalization and matching edge cases
- [ ] Consider historical data strategy for old case IDs

---

#### Notice Legislation Investigation

**Notices have legislation data stored in different fields by agency:**

| Agency | Total Notices | `offence_breaches` | `legal_act` | `legal_section` |
|--------|---------------|-------------------|-------------|-----------------|
| FRA | 8,411 | 4,292 | 0 | 0 |
| EA | 1,017 | 0 | 0 | 928 |
| SEPA | 143 | 22 | 0 | 0 |
| CAA | 34 | 34 | 0 | 0 |
| HSE | 20 | 20 | 0 | 0 |
| ORR | 12 | 0 | 0 | 0 |

**Key findings:**

1. **FRA `offence_breaches`** contains notice CONDITIONS (e.g., "First floor must not be used for sleeping"), NOT legislation references

2. **EA `legal_section`** contains regulation references (e.g., "Reg 36 - Comply with conditions and remedy pollution") - 928 notices have this

3. **CAA/HSE `offence_breaches`** contains actual legislation (e.g., "Legislation: Regulation 261/2004")

**Root cause for EA notices:**
The `process_notice_with_legislation_linking` function exists in `ea/notice_processor.ex` but is **NEVER CALLED**. 

The call chain is:
```
ea.ex:process_ea_notice_record 
  → NoticeProcessor.process_and_create_notice_with_status
    → process_and_create_notice (line 196)
      → create_notice_from_processed  ← SKIPS legislation linking!
```

Should call `process_notice_with_legislation_linking` instead.

**Fix required:**
Change `process_and_create_notice` to call `process_notice_with_legislation_linking` instead of `create_notice_from_processed`.

---

#### Summary: Why Legislation/Offences Tables Are Empty

| Issue | Cases Affected | Root Cause |
|-------|----------------|------------|
| HSE cases missing breach data | 6,255 | Bulk import didn't fetch breach detail pages |
| EA notices legislation not linked | 928 | `process_notice_with_legislation_linking` never called |
| FRA notices | 4,292 | `offence_breaches` contains conditions, not legislation |
| Other agencies | Various | Need similar investigation |

**Phase 2.3 Status:** ⚠️ INVESTIGATION COMPLETE - Awaiting decision on remediation approach

### Phase 2.4: Relationship Integrity

- [ ] Verify all cases have valid agency_id
- [ ] Verify all notices have valid agency_id
- [ ] Check case <-> offender relationships
- [ ] Check notice <-> offender relationships
- [ ] Identify any orphaned records

### Phase 2.5: Data Consistency Checks

- [ ] Check for null/empty required fields
- [ ] Validate date formats and ranges
- [ ] Check regulator_id uniqueness per agency
- [ ] Verify offence_result and offence_action_type values

### Phase 2.6: Generate QA Report

- [ ] Summary statistics by agency
- [ ] List of identified issues
- [ ] Recommended fixes
- [ ] Sign-off checklist

---

## Part 3: Production Migration

### Phase 3.1: Pre-Migration Checklist

- [ ] All Part 1 scraping complete
- [ ] All Part 2 QA issues resolved
- [ ] Production database schema matches dev
- [ ] Production ElectricSQL running
- [ ] Backup of dev database taken

### Phase 3.2: Export Dev Data

```bash
# Export tables in dependency order
pg_dump -h localhost -p 5434 -U postgres -d sertantai_enforcement_dev \
  --data-only \
  --table=agencies \
  --table=offenders \
  --table=legislation \
  --table=cases \
  --table=notices \
  > /tmp/sertantai_enforcement_data.sql
```

- [ ] Create export script
- [ ] Run export
- [ ] Verify export file size and content

### Phase 3.3: Prepare Production Database

- [ ] Verify production database exists (`sertantai_enforcement_prod`)
- [ ] Run migrations on production
- [ ] Verify schema matches dev

### Phase 3.4: Import to Production

```bash
# On production server
PGPASSWORD=xxx psql -h postgres -U postgres -d sertantai_enforcement_prod < /tmp/sertantai_enforcement_data.sql
```

- [ ] Transfer export file to production
- [ ] Run import
- [ ] Verify record counts match

### Phase 3.5: Post-Migration Verification

- [ ] Compare record counts (dev vs prod)
- [ ] Spot-check random records
- [ ] Test frontend data display
- [ ] Test ElectricSQL sync
- [ ] Verify all agencies visible in UI

### Phase 3.6: ElectricSQL Cache Reset

After data import, Electric needs to resync:

```bash
# Safe restart to pick up new data
./scripts/deployment/deploy-prod.sh --electric-clear-cache
```

- [ ] Restart Electric with cache clear
- [ ] Verify shapes are syncing
- [ ] Test frontend real-time updates

---

## Session Log

### 2025-12-18 - Legislation Import and Database Backup

**Actions:**

1. **Legislation Register Import**
   - Source: `/home/jason/Documents/sertantai_data/export - UK - Grid.csv` (2,450 records from Baserow)
   - Script: `scripts/data/import_legislation_from_baserow.exs`
   - Result: 2,449 imported, 1 duplicate error (Landfill Scotland Regulations 2003)
   - Breakdown: 1,583 regulations, 705 orders, 131 acts, 27 rules, 2 schemes, 1 measure

2. **Database Backup Created**
   - Location: `/home/jason/Documents/sertantai_data/sertantai_enforcement_dev_backup_20251218_172605.dump`
   - Size: 16.6 MB
   - Format: PostgreSQL custom format (use `pg_restore` to recover)

3. **CLAUDE.md Updated**
   - Added critical database configuration section
   - Documented correct database name: `sertantai_enforcement_dev`
   - Listed wrong database names to avoid
   - Documented Docker volume history and data loss context

**Restore Command (if needed):**
```bash
PGPASSWORD=postgres pg_restore -h localhost -p 5434 -U postgres -d sertantai_enforcement_dev --clean --if-exists /home/jason/Documents/sertantai_data/sertantai_enforcement_dev_backup_20251218_172605.dump
```

### 2025-12-18 - EA Notice Legislation Linking Fix (TDD)

**Problem:** The `legislation` and `offences` tables were empty because `NoticeProcessor.process_and_create_notice` bypassed the `process_notice_with_legislation_linking` function.

**TDD Approach:**
1. Created failing tests: `test/ehs_enforcement/scraping/ea/notice_legislation_test.exs`
2. 6 tests verifying offence/legislation records are created when processing EA notices
3. Tests initially failed confirming the bug

**Fixes Applied:**
1. `lib/ehs_enforcement/scraping/ea/notice_processor.ex`:
   - Changed `process_and_create_notice` to call `process_notice_with_legislation_linking`
   - Fixed regex in `extract_year_from_ea_act` (non-capturing group)
   - Fixed `extract_number_from_ea_context` to return strings not integers

2. `lib/ehs_enforcement/utility.ex`:
   - Fixed `normalize_legislation_title` to properly capitalize words after punctuation
   - "(england" now correctly becomes "(England"

**Result:** All 1,483 tests pass. Commit: `8270ef09`

### 2025-12-17 - EA Cases Recovery from ehs_enforcement Volume

**Problem:** User noticed scrape sessions showed 4,160 EA cases created but only 33 in database.

**Investigation:**
1. Found multiple Docker volumes with fragmented data
2. `ehs_enforcement_ehs_postgres_data` volume contained 563 EA cases not in current DB
3. Current DB scrape sessions (Dec 4-5) showed 4,160 `cases_created` but data was never persisted
4. The 4,160 cases were lost - scraper incremented counters but data wasn't saved (likely DB connection issue)

**Recovery Process:**
1. Mounted `ehs_enforcement_ehs_postgres_data` volume on port 5438
2. Exported 563 EA cases with offender data to CSV
3. Created SQL import script to:
   - Insert 28 unique offenders not already in current DB
   - Insert 563 EA cases with proper foreign key mapping
4. Successfully imported all data

**Result:**
- EA cases: 33 → 596 (+563)
- Total offenders: 29,529 → 29,557 (+28)
- Total cases: 6,631 → 7,194 (+563)

### 2025-12-17 - Notices Recovery from Orphaned Volume

**Problem:** Current database was missing most scraped data. Investigation found:
- Two Docker volumes exist: `sertantai-enforcement_postgres_data` (current) and `sertantai-enforcement_postgres_dev_data` (old)
- Old volume contained all previously scraped data

**Recovery Process:**
1. Started temp postgres container with old volume on port 5437
2. Compared data between volumes:
   - Cases: Both had 6,631 records (identical)
   - Notices: Old had 8,661, current had 0 (MISSING!)
   - Offenders: Both had 29,529 records (identical)
3. Schema difference: Old notices table had `airtable_id` column that current doesn't have
4. Exported notices using CSV with explicit column selection (excluding airtable_id)
5. Successfully imported 8,661 notices

**Cleanup:** Removed temp containers and temp files

### 2025-12-17 - Session Created

- Created session document for data completion, QA, and migration
- Analyzed current database state:
  - Only 2 agencies exist (HSE, EA) - 7 missing
  - HSE has 6,255 cases but 0 notices
  - EA has 330 cases and 4,410 notices
  - 22,810 offenders (potential duplicates)
  - 0 legislation records
- Identified major gaps from audit session comparison
- Outlined 3 parts with phases for systematic completion

---

## Notes

- Previous audit session: `.claude/sessions/z2025-12-03-agency-audit.md`
- All 9 agency scrapers are implemented and tested
- Admin UI supports all 9 agencies at `/admin/scrape`
- Oban scheduled jobs configured for all agencies
- Production deployment successful (2025-12-17)

---

## Quick Reference

### Database Connection (Dev)
```bash
PGPASSWORD=postgres psql -h localhost -p 5434 -U postgres -d sertantai_enforcement_dev
```

### Run Scraper via Admin UI
1. Navigate to `http://localhost:4002/admin/scrape`
2. Select agency from dropdown
3. Configure options
4. Click Start

### Run Scraper via IEx
```elixir
# Start scraping for an agency
EhsEnforcement.Scraping.Agencies.Hse.start_scraping(%{})
```

### Check Record Counts
```sql
SELECT 
  (SELECT COUNT(*) FROM cases) as cases,
  (SELECT COUNT(*) FROM notices) as notices,
  (SELECT COUNT(*) FROM offenders) as offenders,
  (SELECT COUNT(*) FROM agencies) as agencies;
```
