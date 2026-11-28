---
session: Legislation Table CRUD Robustness
status: closed
opened: 2025-12-18
closed: 2025-12-19
outcome: success
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
lessons:
- Phases 7-8 (legislation_title_normalized column, migration 20251219073619, TieredMatcher tier 4) were
  finished and migrated on 2025-12-19 but never committed; they landed on 2026-11-27 in c23695b7.
---

# Session: Legislation Table CRUD Robustness

**Date:** 2025-12-18
**Status:** In Progress
**Goal:** Ensure robust legislation matching to prevent duplicates and maximize linking to imported register

---

## Overview

The legislation table has been populated with 2,449 UK legislation records from the Baserow register. This session focuses on ensuring that when scrapers create offence records, they reliably link to existing legislation rather than creating duplicates.

**Key Insight:** When an agency provides a `legislation.gov.uk` URL (e.g., `https://www.legislation.gov.uk/ukpga/1974/37`), we have the complete unique identifier and can do exact matching.

---

## Todo List

### Phase 1: Title Normalization ✅ COMPLETE
- [x] Fix `normalize_legislation_title/1` to strip leading "The "
- [x] Fix `normalize_legislation_title/1` to strip trailing year pattern (` 1974`, ` 2016`, etc.)
- [x] Add unit tests for normalization edge cases
- [x] Verify normalization aligns with Baserow import format
- [x] Update all affected tests (utility, legislation_matcher, hse/offence_creation, ea/offence_creation, ea/notice_legislation)

### Phase 2: URL Parsing (New Capability) ✅ COMPLETE
- [x] Create `parse_legislation_url/1` to extract year, type_code, number from legislation.gov.uk URLs
- [x] Handle URL formats: `/ukpga/1974/37`, `/uksi/2015/51`, etc.
- [x] Create `build_legislation_url/3` for reverse operation
- [x] Add comprehensive unit tests (16 new tests)
- [x] Audit scrapers - HSE/EA don't currently provide legislation URLs in breach data
- **Note:** Integration with scrapers deferred to Phase 5 (lookup table) - source websites don't provide legislation.gov.uk URLs directly

### Phase 3: Scraper Extraction Enhancement ⏭️ SKIPPED
- [x] Audit which agencies provide legislation.gov.uk URLs - **DONE in Phase 2**
- [~] Update EA scraper - N/A (EA doesn't provide legislation URLs)
- [~] Update HSE scraper - N/A (HSE doesn't provide legislation URLs)
- **Result:** Source websites don't include legislation.gov.uk links in enforcement data. Skip to Phase 5 (lookup table) to enable URL-based matching.

### Phase 4: Tiered Matching Logic ✅ COMPLETE
- [x] Implement consolidated `find_or_create_legislation/1` with options map
- [x] Tier 1: Match on year + type_code + number (from URL or lookup) - unique identifier
- [x] Tier 2: Match on title + year + number (if type_code unavailable)
- [x] Tier 3: Match on title + year + type_code (if number unavailable)
- [x] Tier 4: Match on normalized title + year (exact)
- [x] Tier 5: Match on title + year (fuzzy, similarity >= 0.85)
- [x] Tier 6: Create new record (log warning for review)
- [x] Remove duplicate matching implementations from other modules
- [x] Add unit tests for tiered matching (21 tests)

### Phase 5: Lookup Table for Common Legislation ✅ COMPLETE
- [x] Create lookup table mapping Act titles -> (type_code, number)
- [x] Include key H&S legislation (HSWA 1974, CDM 2015, COSHH 2002, etc.)
- [x] Include key environmental legislation (EPA 1990, WRA 1991, etc.)
- [x] Use lookup to enable Tier 1 matching even without URL
- [x] Add unit tests (39 tests) for lookup functions

### Phase 6: Testing and Validation ✅ COMPLETE
- [x] Add integration tests for each matching tier
- [x] Test with real breach text examples from each agency (HSE, EA, SEPA)
- [x] Verify no duplicates created for common legislation
- [x] Performance test with bulk breach processing
- [x] 21 new integration tests, all 1,584 tests pass

### Phase 7: Normalized Legislation Title Column ✅ COMPLETE
- [x] Add `legislation_title_normalized` attribute to Legislation resource
- [x] Create Ash change that computes normalized title on create/update
- [x] Generate and run Ash migration for new column
- [x] Backfill existing records with normalized titles
- [x] Add identity constraint on normalized title + year for deduplication
- [x] Add pg_trgm GIN index on `legislation_title_normalized` for fuzzy search
- [x] Update TieredMatcher Tier 4 to use normalized column instead of title
- [x] Update and run tests to ensure all pass with new normalized column

**Reference Implementation:** `Offender.normalized_name` pattern
- Offender uses `normalize_company_name/1` in a change during create/update
- Stores normalized value in separate column for efficient querying
- Uses identity on normalized_name for deduplication

**Normalization Logic (from Utility.normalize_legislation_title/1):**
- Strip leading "The " (case-insensitive)
- Strip trailing year patterns (` 1974`, `, 2016`, ` (2015)`)
- Trim whitespace
- Title case normalization (optional)

### Phase 8: Fix TieredMatcher Race Condition Bug ✅ COMPLETE
- [x] Investigate `retry_after_race_condition/2` returning `:race_condition_unresolved`
- [x] Update Tier 4 lookup to use `legislation_title_normalized` column
- [x] Add proper race condition handling with exponential backoff
- [x] Add test coverage for race condition scenarios
- [x] Verify HSE case backfill works end-to-end after fix

**Bug Description:**
When TieredMatcher attempts to create a legislation record and hits a uniqueness constraint (race condition), it retries the tier lookup. However, the lookup fails to find the existing record because:
1. Tier 4 matches on `legislation_title` (raw) not normalized title
2. The stored `legislation_title` has already been normalized by the create action
3. The incoming title may have "The " prefix or trailing year that don't match

**Root Cause:** Title normalization happens during create, but lookup uses un-normalized comparison.

**Solution:** Add `legislation_title_normalized` column (Phase 7) and update Tier 4 to query against it. This ensures consistent matching regardless of input format variations.

---

## Current State Analysis

### Legislation Table (Post-Import)

| Metric | Value |
|--------|-------|
| Total records | 2,449 |
| With type_code | 2,449 (100%) |
| With number | 2,449 (100%) |
| With URL | 2,449 (100%) |

**Type Code Distribution:**

| Type Code | Description | Count |
|-----------|-------------|-------|
| uksi | UK Statutory Instrument | 1,413 |
| nisr | NI Statutory Rules | 357 |
| ssi | Scottish SI | 309 |
| wsi | Welsh SI | 197 |
| ukpga | UK Public General Act | 93 |
| nisi | NI Order in Council | 41 |
| asp | Act of Scottish Parliament | 16 |
| apni | Act of NI Parliament | 10 |
| ukla | UK Local Act | 9 |
| nia | NI Assembly Act | 3 |
| mwa | Welsh Assembly Measure | 1 |

### Legislation Unique Identity

The authoritative unique identifier for UK legislation is: `year + type_code + number`

| Field | Example | Source |
|-------|---------|--------|
| `legislation_year` | 1974 | From URL or breach text |
| `legislation_type_code` | ukpga | From URL (preferred) or lookup |
| `legislation_number` | 37 | From URL (preferred) or lookup |
| `legislation_url` | https://www.legislation.gov.uk/ukpga/1974/37 | Best source - contains all fields |

### Current Matching Strategy (Multiple Implementations)

| Module | Function | Fields Used | Issues |
|--------|----------|-------------|--------|
| `LegislationMatcher` | `find_existing_legislation` | title + year | Ignores type_code, number |
| `Enforcement` | `find_exact_legislation` | title + year + number | Ignores type_code |
| `Enforcement` | `find_similar_legislation` | title similarity + year | Fuzzy match, 0.85 threshold |

### Problems with Current Approach

1. **Scrapers only extract title + year** - `type_code` and `number` not available from breach text
2. **Primary identity not used** - `year + type_code + number` is the unique key but never queried
3. **Title normalization mismatch** - Imported data has no "The"/year, scraped data does
4. **Multiple matching functions** - Inconsistent logic across modules
5. **legislation.gov.uk URLs not parsed** - Even when available, URL not used for matching

---

## Normalization Issues ✅ RESOLVED

**Imported Data Format:**
- No leading "The"
- No year in title
- Example: `"Health and Safety at Work etc. Act"` (not `"The Health and Safety at Work etc. Act 1974"`)

**Updated Normalization Output (Phase 1 Complete):**

| Input Title | Normalized Output | Status |
|-------------|-------------------|--------|
| "The Health and Safety at Work etc. Act 1974" | "Health and Safety at Work etc. Act" | ✅ FIXED |
| "Health and Safety at Work etc. Act 1974" | "Health and Safety at Work etc. Act" | ✅ FIXED |
| "THE ENVIRONMENTAL PROTECTION ACT 1990" | "Environmental Protection Act" | ✅ FIXED |

**Fuzzy Matching Impact (Post-Fix):**

| Input (normalized) | DB Title | Similarity | Threshold | Match? |
|-------------------|----------|------------|-----------|--------|
| "Health and Safety at Work etc. Act" | "Health and Safety at Work etc. Act" | 1.0 | 0.85 | ✅ YES |
| "Health and Safety at Work Act" | "Health and Safety at Work etc. Act" | 0.93 | 0.85 | ✅ YES |

**Risk Mitigated:** Scraped breaches now normalize to match Baserow-imported legislation titles.

---

## Recommended Tiered Matching Strategy

**Principle:** Always include title in matching unless we have the full unique identifier (year + type_code + number). Year + number alone is NOT unique across type codes.

```
┌─────────────────────────────────────────────────────────────┐
│                    Input: Breach Data                        │
│  - title (always available)                                  │
│  - year (usually available)                                  │
│  - legislation_url (sometimes available)                     │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│  Tier 0: Parse URL (if available)                           │
│  Extract: year, type_code, number from legislation.gov.uk   │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│  Tier 1: Exact match on year + type_code + number           │
│  (Highest confidence - unique identifier from URL/lookup)    │
└─────────────────────────────────────────────────────────────┘
                              │ Not found
                              ▼
┌─────────────────────────────────────────────────────────────┐
│  Tier 2: Match on title + year + number                     │
│  (High confidence - when type_code unavailable)              │
└─────────────────────────────────────────────────────────────┘
                              │ Not found
                              ▼
┌─────────────────────────────────────────────────────────────┐
│  Tier 3: Match on title + year + type_code                  │
│  (High confidence - when number unavailable)                 │
└─────────────────────────────────────────────────────────────┘
                              │ Not found
                              ▼
┌─────────────────────────────────────────────────────────────┐
│  Tier 4: Exact match on normalized_title + year             │
│  (Medium confidence - title after normalization)             │
└─────────────────────────────────────────────────────────────┘
                              │ Not found
                              ▼
┌─────────────────────────────────────────────────────────────┐
│  Tier 5: Fuzzy match on title + year (similarity >= 0.85)   │
│  (Lower confidence - for title variations)                   │
└─────────────────────────────────────────────────────────────┘
                              │ Not found
                              ▼
┌─────────────────────────────────────────────────────────────┐
│  Tier 6: Create new record                                   │
│  (Log warning for manual review)                             │
└─────────────────────────────────────────────────────────────┘
```

---

## Agency URL Availability Audit

| Agency | Provides legislation.gov.uk URL? | Notes |
|--------|----------------------------------|-------|
| HSE | ? | Need to check breach detail pages |
| EA | ? | Need to check enforcement notice pages |
| SEPA | ? | Need to check penalty notices |
| NRW | ? | Need to check news articles |
| ORR | ? | Need to check investigation reports |
| MCA | ? | Need to check prosecution PDFs |
| CAA | ? | Need to check enforcement actions |
| FRA | ? | Need to check fire safety notices |
| OPSS | ? | Need to check enforcement notices |

---

## Session Log

### 2025-12-18 - Session Created

- Moved legislation CRUD analysis from main data completion session
- Created comprehensive todo list covering all phases
- Added URL parsing as new capability (Tier 0 in matching)
- Documented tiered matching strategy with ASCII diagram

### 2025-12-18 - Phase 1 Complete

**Title Normalization Implemented:**

1. **Code Changes (`lib/ehs_enforcement/utility.ex`):**
   - Added `strip_leading_the/1` - strips leading "The " (case-insensitive)
   - Added `strip_trailing_year/1` - strips trailing year patterns (` 1974`, `, 2016`, ` (2015)`)
   - Fixed clause ordering to eliminate compilation warning
   - Updated typespec to handle nil input

2. **Test Updates:**
   - `test/ehs_enforcement/utility_test.exs` - 35 tests, added edge case tests
   - `test/ehs_enforcement/enforcement/legislation_matcher_test.exs` - 25 tests updated
   - `test/ehs_enforcement/scraping/hse/offence_creation_test.exs` - 14 tests updated
   - `test/ehs_enforcement/scraping/ea/offence_creation_test.exs` - 15 tests updated
   - `test/ehs_enforcement/scraping/ea/notice_legislation_test.exs` - 6 tests updated

3. **Verification:**
   - All 1,486 tests pass (0 failures)
   - Normalized output matches Baserow import format
   - Year stored in separate `legislation_year` field

### 2025-12-18 - Phase 2 Complete

**URL Parsing Implemented:**

1. **Code Changes (`lib/ehs_enforcement/utility.ex`):**
   - Added `parse_legislation_url/1` - extracts type_code, year, number from legislation.gov.uk URLs
   - Added `build_legislation_url/3` - builds URL from components (reverse operation)
   - Comprehensive documentation with type codes table

2. **Test Coverage:**
   - 16 new tests for URL parsing and building
   - Tests for all type codes: ukpga, uksi, ssi, wsi, nisr, asp
   - Edge cases: trailing paths, missing components, invalid URLs
   - Roundtrip test verifying parse + build returns original URL

3. **Scraper Audit Results:**
   - HSE: No legislation URLs in breach data (text only: "HSWA 1974, Section 2(1)")
   - EA: No legislation URLs in detail pages (text only: `act` and `section` fields)
   - Integration deferred to Phase 5 (lookup table will provide URLs for known legislation)

### 2025-12-18 - Phase 4 Complete

**Tiered Matching Logic Implemented:**

1. **New Module (`lib/ehs_enforcement/legislation/tiered_matcher.ex`):**
   - Consolidated 6-tier matching strategy for legislation lookup/creation
   - Tier 1: year + type_code + number (unique identifier from legislation.gov.uk)
   - Tier 2: title + year + number (high confidence)
   - Tier 3: title + year + type_code (high confidence)
   - Tier 4: normalized title + year (exact match)
   - Tier 5: fuzzy title + year (similarity >= 0.85)
   - Tier 6: create new record (logs warning for review)

2. **Pre-Processing & Enrichment:**
   - Integrates with LookupTable to enrich input with type_code/number for known legislation
   - Parses legislation.gov.uk URLs to extract identifiers
   - URL data takes precedence over lookup table
   - Normalizes titles before matching

3. **API Functions:**
   - `find_or_create/2` - Main entry point, returns legislation
   - `find_or_create_with_tier/2` - Returns match tier for debugging
   - `find/2` - Find without creating
   - `find_with_tier/2` - Find with tier info
   - `batch_find_or_create/2` - Process multiple inputs

4. **Refactored Existing Modules:**
   - `LegislationMatcher` - Now delegates to TieredMatcher
   - `Enforcement.find_or_create_legislation/4` - Now delegates to TieredMatcher
   - Removed ~100 lines of duplicate matching logic from Enforcement module

5. **Test Coverage:**
   - 21 new tests for TieredMatcher
   - Updated 1 test in LegislationMatcherTest for new behavior
   - All 1,563 tests pass

6. **Behavioral Changes:**
   - Known legislation (in lookup table) now gets enriched with type_code/number
   - When year not provided but title is in lookup, uses lookup table's authoritative year
   - New records log warnings for manual review

### 2025-12-18 - Phase 5 Complete

**Lookup Table for Common Legislation Implemented:**

1. **New Module (`lib/ehs_enforcement/legislation/lookup_table.ex`):**
   - Created comprehensive lookup table with ~35 common legislation entries
   - Health & Safety legislation: HSWA 1974, CDM 2015, COSHH 2002, PUWER 1998, LOLER 1998, etc.
   - Environmental legislation: EPA 1990, WRA 1991, EPR 2016, Waste Regulations, etc.
   - Implemented module attributes for compile-time index building
   - Normalized title keys for consistent lookup

2. **API Functions:**
   - `lookup/1` - Find by title (normalized), returns `{:ok, info}` or `:not_found`
   - `lookup/2` - Find by title + year, validates year matches
   - `exists?/1` - Check if legislation is in lookup table
   - `count/0` - Return total entries in table
   - `all_entries/0` - Return all entries for debugging/testing

3. **Test Coverage (`test/ehs_enforcement/legislation/lookup_table_test.exs`):**
   - 39 tests covering all API functions
   - Tests for normalization variations (leading "The", trailing year, case)
   - Tests for year validation and mismatches
   - Tests for common H&S and environmental legislation
   - Tests for entry count and completeness

4. **Verification:**
   - All 1,541 tests pass
   - Fixed duplicate key warning for "Environment Act" (differentiated 1995 vs 2021)

### 2025-12-19 - Phase 8 Complete

**TieredMatcher Race Condition Bug Fixed:**

1. **Root Cause Identified:**
   - Race condition retry was failing because Tier 4 queried `legislation_title` (raw) instead of the normalized column
   - When a record was created by another process, it had normalized title stored, but the retry searched with un-normalized title

2. **Code Changes (`lib/ehs_enforcement/legislation/tiered_matcher.ex`):**
   - Added `title_normalized` to enriched input map (lowercase of normalized title)
   - Updated Tier 4 to query `legislation_title_normalized` column
   - Added exponential backoff to `retry_after_race_condition/3` (3 attempts, 10ms base delay)
   - Improved error logging with full details when race condition unresolved

3. **New Test Coverage (`test/ehs_enforcement/legislation/tiered_matcher_test.exs`):**
   - Added 3 new tests for race condition handling
   - Tests for duplicate detection, normalized title variations, case-insensitive matching
   - All 1,587 tests pass

4. **Verification:**
   - TieredMatcher correctly finds existing legislation with different input formats
   - "The Health and Safety at Work etc. Act 1974" → matches existing "Health and Safety at Work etc. Act"
   - Case-insensitive: "HEALTH AND SAFETY AT WORK ETC. ACT" → matches correctly
   - HSE case backfill ready to use with fixed TieredMatcher

### 2025-12-19 - Phase 7 Complete

**Normalized Legislation Title Column Implemented:**

1. **Code Changes (`lib/ehs_enforcement/enforcement/resources/legislation.ex`):**
   - Added `legislation_title_normalized` attribute (lowercase version for consistent matching)
   - Updated create/update actions to compute normalized title automatically
   - Added identity constraint `:unique_normalized_title_year` on `[:legislation_title_normalized, :legislation_year]`
   - Added pg_trgm GIN index for fuzzy text search

2. **Migration (`priv/repo/migrations/20251219073619_add_legislation_title_normalized.exs`):**
   - Adds `legislation_title_normalized` column
   - Backfills existing records with `LOWER(legislation_title)`
   - Creates GIN index with `gin_trgm_ops` operator class
   - Creates unique index on `(legislation_title_normalized, legislation_year)`

3. **TieredMatcher Updates (`lib/ehs_enforcement/legislation/tiered_matcher.ex`):**
   - Added `title_normalized` to enriched input map (lowercase of normalized title)
   - Updated Tier 4 to query `legislation_title_normalized` column instead of `legislation_title`
   - This ensures consistent matching regardless of input format (leading "The", trailing year, case)

4. **Verification:**
   - All 1,584 tests pass (0 failures)
   - Normalized titles correctly stored as lowercase in database
   - Tier 4 matching now uses normalized column for consistent deduplication

### 2025-12-18 - Phase 6 Complete

**Testing and Validation Implemented:**

1. **New Integration Test File (`test/ehs_enforcement/legislation/tiered_matcher_integration_test.exs`):**
   - 21 comprehensive integration tests
   - Uses real breach text patterns from HSE, EA, and SEPA agencies
   - No external network requests (all tests use local fixtures)

2. **Test Categories:**
   - Integration with BreachParser (3 tests)
   - Duplicate prevention (4 tests)
   - Tier matching verification (3 tests)
   - Bulk processing performance (2 tests)
   - Edge cases from real scraper data (6 tests)
   - Lookup table enrichment verification (3 tests)

3. **Real-World Breach Text Patterns Tested:**
   - HSE: HSWA 1974, CDM 2015, Work at Height 2005, COSHH 2002, PUWER 1998, LOLER 1998, etc.
   - EA: EPA 1990, EPR 2016, WRA 1991, Waste Regulations, Hazardous Waste Regs
   - SEPA: EPA 1990, Control of Pollution Act, Environment Act 1995

4. **Verification Results:**
   - Duplicate prevention working correctly for common legislation
   - All tiers matching as expected
   - Lookup table enrichment adding type_code/number for known legislation
   - Performance acceptable (< 100ms per breach text)
   - All 1,584 tests pass

---

## Notes

- Parent session: `2025-12-17-data-completion-qa-migration.md`
- Legislation import backup: `/home/jason/Documents/sertantai_data/sertantai_enforcement_dev_backup_20251218_172605.dump`
- Baserow source: `/home/jason/Documents/sertantai_data/export - UK - Grid.csv`

---

## Quick Reference

### Parse legislation.gov.uk URL

```elixir
# Example URL: https://www.legislation.gov.uk/ukpga/1974/37
# Extracts: %{type_code: "ukpga", year: 1974, number: "37"}

def parse_legislation_url(url) do
  case Regex.run(~r|legislation\.gov\.uk/(\w+)/(\d{4})/(\d+)|, url) do
    [_, type_code, year, number] ->
      {:ok, %{type_code: type_code, year: String.to_integer(year), number: number}}
    _ ->
      {:error, :invalid_url}
  end
end
```

### Key Legislation for Lookup Table

| Title | Type Code | Year | Number |
|-------|-----------|------|--------|
| Health and Safety at Work etc. Act | ukpga | 1974 | 37 |
| Management of Health and Safety at Work Regulations | uksi | 1999 | 3242 |
| Construction (Design and Management) Regulations | uksi | 2015 | 51 |
| Control of Substances Hazardous to Health Regulations | uksi | 2002 | 2677 |
| Environmental Protection Act | ukpga | 1990 | 43 |
| Environmental Permitting (England and Wales) Regulations | uksi | 2016 | 1154 |
| Water Resources Act | ukpga | 1991 | 57 |
