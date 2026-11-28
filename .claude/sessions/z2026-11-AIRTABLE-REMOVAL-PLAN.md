---
session: Airtable Code Removal Plan
status: closed
opened: 2025-11-24
closed: 2025-11-24
outcome: success
summary: 'Legacy session doc (before the 2026-11-27 session format). Frontmatter added on 2026-11-28:
  status and outcome come from the doc''s own status line, and `closed` is the file''s last-modified date.'
---

# Airtable Code Removal Plan

**Date:** 2025-11-24
**Status:** Planning
**Priority:** Medium
**Benefit:** Eliminates 5 DOS vulnerabilities, reduces codebase complexity

## Overview

The project has migrated away from Airtable as its primary data source to a PostgreSQL + Phoenix + Svelte architecture. The Airtable integration code is now legacy and can be safely removed.

**Impact of Removal:**
- ✅ Eliminates 5 DOS.StringToAtom warnings in Airtable integration
- ✅ Removes unused code (~2000+ lines)
- ✅ Simplifies codebase maintenance
- ✅ Removes dependency on Airtable API credentials

---

## Current Airtable Usage Analysis

### ✅ Already Migrated

#### Case Resource
- **Migration**: `20251022071558_rename_airtable_id_to_case_reference_and_composite_key.exs`
- **Status**: `airtable_id` field renamed to `case_reference` in October 2025
- **Database**: No `airtable_id` column in `cases` table
- **Code**: No references to `airtable_id` in `lib/ehs_enforcement/enforcement/resources/case.ex`

### ⚠️ Still Has Airtable Field

#### Notice Resource
- **File**: `lib/ehs_enforcement/enforcement/resources/notice.ex`
- **Lines**: 74, 159, 270
- **Field**: `attribute(:airtable_id, :string)`
- **Status**: Field exists but likely unused
- **Action**: Can be removed (will require migration to drop column)

---

## Files to Remove

### Category 1: Airtable Integration Modules (14 files)

All files in `lib/ehs_enforcement/integrations/airtable/`:

1. ✅ `airtable_params.ex` - DOS warning on line 79
2. ✅ `at_bases.ex` - DOS warning on line 89
3. ✅ `at_bases_legl.ex` - DOS warning on line 89
4. ✅ `at_bases_tables.ex`
5. ✅ `at_fields.ex`
6. ✅ `at_formulas.ex`
7. ✅ `at_tables.ex`
8. ✅ `at_views.ex`
9. ✅ `endpoint.ex`
10. ✅ `get.ex`
11. ✅ `headers.ex`
12. ✅ `patch.ex`
13. ✅ `post.ex`
14. ✅ `records.ex`
15. ✅ `req_client.ex`
16. ✅ `uk_airtable.ex`
17. ✅ `url.ex`

**Total Lines**: ~1500 lines of code

---

### Category 2: Airtable Sync Module (1 file)

1. ✅ `lib/ehs_enforcement/sync/airtable_importer.ex`
   - DOS warnings on lines 161, 194
   - **Used by**: Manual import scripts only (see Category 4)
   - **Size**: ~300 lines

---

### Category 3: Legacy HSE Modules with Airtable Dependencies (2 files)

1. ⚠️ `lib/ehs_enforcement/agencies/hse/breaches.ex`
   - **Line 8**: `alias EhsEnforcement.Integrations.Airtable, as: AT`
   - **Contains**: Hardcoded Airtable record IDs (rec*)
   - **Used by**: `lib/ehs_enforcement/agencies/hse/notices.ex` only
   - **Status**: Not used by active code

2. ⚠️ `lib/ehs_enforcement/agencies/hse/notices.ex`
   - **Uses**: `EhsEnforcement.Agencies.Hse.Breaches`
   - **Uses**: Airtable integration for notice parsing
   - **Used by**: No other modules
   - **Status**: Legacy HSE notice processing (replaced by scraping)

**Analysis**: Both modules are unused. The current HSE scraping uses:
- `lib/ehs_enforcement/scraping/hse/case_processor.ex`
- `lib/ehs_enforcement/scraping/hse/case_scraper.ex`
- `lib/ehs_enforcement/scraping/hse/notice_processor.ex`

---

### Category 4: Manual Import Scripts (7+ files)

Scripts in `scripts/data/` that import from Airtable:

1. ✅ `airtable_import.sh` - Bash script for Airtable import
2. ✅ `airtable_sync.sh` - Bash script for Airtable sync
3. ✅ `clean_and_reimport.exs` - Uses `AirtableImporter`
4. ✅ `import.exs` - Uses `AirtableImporter`
5. ✅ `import_1000_cases.exs` - Bulk case import from Airtable
6. ✅ `import_1000_notices.exs` - Bulk notice import from Airtable
7. ✅ `import_1000_records.exs` - Bulk record import from Airtable
8. ✅ `offender.exs` - Uses `AirtableImporter`
9. ✅ `test_notice_import.exs` - Test notice import from Airtable

**Status**: These are one-time import scripts, no longer needed

---

### Category 5: Documentation Files

Documentation mentioning Airtable (move to archive or update):

1. `docs-dev/dev/deployment/reference/AIRTABLE_SYNC_DEPLOYMENT.md`
2. `docs-dev/dev/airtable_import_human_workflow.md`
3. Various references in CLAUDE.md, README.md, etc.

**Action**: Move to `docs-dev/archive/` or update to reflect PostgreSQL-first architecture

---

## Files to Update (Not Remove)

### 1. Notice Resource

**File**: `lib/ehs_enforcement/enforcement/resources/notice.ex`

**Changes**:
```elixir
# Remove lines 74, 159, 270:
attribute(:airtable_id, :string)

# Remove from :create action accept list (line 159)
# Remove from :update action accept list (line 270)
```

**Migration Required**: Yes - drop `airtable_id` column from `notices` table

---

### 2. Test Configuration

**File**: `config/test.exs`

**Changes**:
```elixir
# Remove line:
config :ehs_enforcement, :airtable_client, EhsEnforcement.Test.MockAirtableClient
```

**Note**: Check if `MockAirtableClient` module exists and remove it too

---

### 3. Legislation Taxa Module

**File**: `lib/ehs_enforcement/legislation/taxa/lat_taxa.ex`

**Action**: Search for Airtable references and remove if present

---

## Safety Checks Before Removal

### ✅ No Active Routes
```bash
$ grep -r "AirtableImporter" lib/ehs_enforcement_web/
# No results - confirmed safe
```

### ✅ No Controllers Using Airtable
```bash
$ grep -r "Airtable" lib/ehs_enforcement_web/controllers/
# No results - confirmed safe
```

### ✅ No LiveViews Using Airtable
```bash
$ grep -r "Airtable" lib/ehs_enforcement_web/live/
# No results - confirmed safe
```

### ✅ No Test Files for Airtable
```bash
$ find test -name "*airtable*"
# No results - confirmed safe
```

### ✅ No Airtable Dependencies in mix.exs
```bash
$ grep -i airtable mix.exs
# No results - confirmed safe
```

---

## Removal Plan

### Phase 1: Remove Unused Modules (Safe)

**Step 1**: Remove entire Airtable integration directory
```bash
rm -rf lib/ehs_enforcement/integrations/airtable/
```

**Step 2**: Remove Airtable sync module
```bash
rm lib/ehs_enforcement/sync/airtable_importer.ex
```

**Step 3**: Remove legacy HSE notice modules
```bash
rm lib/ehs_enforcement/agencies/hse/breaches.ex
rm lib/ehs_enforcement/agencies/hse/notices.ex
```

**Step 4**: Remove manual import scripts
```bash
rm scripts/data/airtable_import.sh
rm scripts/data/airtable_sync.sh
rm scripts/data/clean_and_reimport.exs
rm scripts/data/import.exs
rm scripts/data/import_1000_*.exs
rm scripts/data/test_notice_import.exs
```

**Impact**: None - no active code uses these modules
**Testing**: Run `mix compile` to ensure no broken references

---

### Phase 2: Update Notice Resource

**Step 1**: Create migration to drop `airtable_id` column
```bash
mix ash.codegen drop_airtable_id_from_notices
```

Or manually create migration:
```elixir
defmodule EhsEnforcement.Repo.Migrations.DropAirtableIdFromNotices do
  use Ecto.Migration

  def up do
    alter table(:notices) do
      remove :airtable_id
    end
  end

  def down do
    alter table(:notices) do
      add :airtable_id, :string
    end
  end
end
```

**Step 2**: Update Notice resource
```elixir
# Remove from lib/ehs_enforcement/enforcement/resources/notice.ex:
# Line 74: attribute(:airtable_id, :string)
# Line 159: :airtable_id (from create accept list)
# Line 270: :airtable_id (from update accept list)
```

**Step 3**: Run migration
```bash
mix ash.migrate
```

**Testing**:
```bash
mix test test/ehs_enforcement/enforcement/
```

---

### Phase 3: Clean Up Configuration

**Step 1**: Remove test mock configuration
```elixir
# Remove from config/test.exs:
config :ehs_enforcement, :airtable_client, EhsEnforcement.Test.MockAirtableClient
```

**Step 2**: Check for and remove mock module
```bash
find test -name "*mock*airtable*" -delete
```

**Testing**: Run full test suite
```bash
mix test
```

---

### Phase 4: Update Documentation

**Step 1**: Archive Airtable documentation
```bash
mkdir -p docs-dev/archive/airtable/
mv docs-dev/dev/deployment/reference/AIRTABLE_SYNC_DEPLOYMENT.md docs-dev/archive/airtable/
mv docs-dev/dev/airtable_import_human_workflow.md docs-dev/archive/airtable/
```

**Step 2**: Update main documentation
- Remove Airtable references from README.md
- Remove Airtable references from CLAUDE.md
- Update GETTING_STARTED.md to reflect PostgreSQL-only setup
- Remove `AT_UK_E_API_KEY` references from environment setup docs

**Step 3**: Add migration note to CHANGELOG or docs
```markdown
## [Removed] Airtable Integration (2025-11-24)

The legacy Airtable integration has been completely removed. The project now uses
PostgreSQL as the single source of truth, with data populated via web scraping
(HSE, EA, SEPA agencies).

**Removed**:
- Airtable API integration modules (17 files)
- Airtable sync/import scripts (9 files)
- Legacy HSE notice processing modules (2 files)
- `airtable_id` field from Notice resource

**Migration Impact**:
- Notices table: `airtable_id` column dropped
- No impact on Cases (already migrated in October 2025)
```

---

## Expected Outcomes

### 🎯 Code Reduction
- **~17 module files removed** (~1,800 lines)
- **~9 script files removed** (~400 lines)
- **Total**: ~2,200 lines of legacy code removed

### 🎯 Security Improvements
- **5 DOS.StringToAtom warnings eliminated**:
  - `airtable_params.ex:79`
  - `at_bases.ex:89`
  - `at_bases_legl.ex:89`
  - `airtable_importer.ex:161`
  - `airtable_importer.ex:194`

### 🎯 Maintenance Benefits
- Simplified codebase (no Airtable API to maintain)
- Removed unused dependencies
- Clearer data flow (PostgreSQL → Web Scraping → Phoenix → Svelte)

### 🎯 Testing Impact
- No test files to update (none exist for Airtable code)
- Full test suite should still pass
- May need to update integration tests if they reference `airtable_id`

---

## Rollback Plan

If removal causes unexpected issues:

**Phase 1 Rollback**: Restore modules from git
```bash
git checkout HEAD -- lib/ehs_enforcement/integrations/airtable/
git checkout HEAD -- lib/ehs_enforcement/sync/airtable_importer.ex
git checkout HEAD -- lib/ehs_enforcement/agencies/hse/breaches.ex
git checkout HEAD -- lib/ehs_enforcement/agencies/hse/notices.ex
git checkout HEAD -- scripts/data/
```

**Phase 2 Rollback**: Revert migration
```bash
mix ecto.rollback  # Restores airtable_id column
```

**Phase 3 Rollback**: Restore config
```bash
git checkout HEAD -- config/test.exs
```

---

## Testing Strategy

### Pre-Removal Testing
1. ✅ Verify no active routes use Airtable (done - confirmed safe)
2. ✅ Verify no controllers use Airtable (done - confirmed safe)
3. ✅ Verify no tests exist for Airtable (done - confirmed safe)
4. ✅ Check current test suite passes: `mix test`

### Post-Phase-1 Testing
```bash
# After removing modules, verify compilation
mix compile --force

# Verify no broken references
mix xref graph --format stats

# Run full test suite
mix test
```

### Post-Phase-2 Testing
```bash
# After migration, verify database schema
mix ecto.migrations

# Test Notice CRUD operations
mix test test/ehs_enforcement/enforcement/notice_test.exs

# Test Notice scraping still works
mix test test/ehs_enforcement/scraping/
```

### Post-Phase-3 Testing
```bash
# Full test suite
mix test

# Verify dev environment starts
iex -S mix phx.server

# Test in browser:
# - Visit /notices
# - Create/edit a notice
# - Verify no errors in logs
```

---

## Progress Tracking

- [ ] **Phase 1: Remove Unused Modules**
  - [ ] Remove `lib/ehs_enforcement/integrations/airtable/` (17 files)
  - [ ] Remove `lib/ehs_enforcement/sync/airtable_importer.ex`
  - [ ] Remove `lib/ehs_enforcement/agencies/hse/breaches.ex`
  - [ ] Remove `lib/ehs_enforcement/agencies/hse/notices.ex`
  - [ ] Remove `scripts/data/airtable_*.sh` (2 files)
  - [ ] Remove `scripts/data/*import*.exs` (7 files)
  - [ ] Test: `mix compile --force`
  - [ ] Test: `mix xref graph --format stats`
  - [ ] Test: `mix test`

- [ ] **Phase 2: Update Notice Resource**
  - [ ] Generate migration: `mix ash.codegen drop_airtable_id`
  - [ ] Review generated migration
  - [ ] Update `notice.ex` - remove `airtable_id` attribute (line 74)
  - [ ] Update `notice.ex` - remove from :create accept (line 159)
  - [ ] Update `notice.ex` - remove from :update accept (line 270)
  - [ ] Run migration: `mix ash.migrate`
  - [ ] Test: `mix test test/ehs_enforcement/enforcement/`

- [ ] **Phase 3: Clean Up Configuration**
  - [ ] Remove mock config from `config/test.exs`
  - [ ] Search for and remove mock modules: `find test -name "*mock*airtable*"`
  - [ ] Test: `mix test`

- [ ] **Phase 4: Update Documentation**
  - [ ] Create archive directory: `mkdir -p docs-dev/archive/airtable/`
  - [ ] Move Airtable docs to archive (2 files)
  - [ ] Update README.md - remove Airtable references
  - [ ] Update CLAUDE.md - remove Airtable references
  - [ ] Update GETTING_STARTED.md - remove `AT_UK_E_API_KEY`
  - [ ] Add removal note to CHANGELOG/migration docs

- [ ] **Final Verification**
  - [ ] Run Sobelow: `mix sobelow` (verify 5 DOS warnings gone)
  - [ ] Run Dialyzer: `mix dialyzer` (check for broken references)
  - [ ] Run full test suite: `mix test`
  - [ ] Start dev server: `iex -S mix phx.server`
  - [ ] Manual testing: Create/edit notices in browser
  - [ ] Git commit: "refactor: remove legacy Airtable integration"
  - [ ] Git push and verify pre-push validation passes

---

## Risk Assessment

### Low Risk ✅
- Removing integration modules (no active usage)
- Removing sync module (scripts only)
- Removing legacy HSE modules (unused)
- Removing import scripts (one-time use)

### Medium Risk ⚠️
- Dropping `airtable_id` from notices table
  - **Mitigation**: Check production database first
  - **Mitigation**: Run migration in dev/staging before production
  - **Mitigation**: Keep migration rollback tested

### Negligible Risk
- No risk of breaking active features (all Airtable code is legacy)
- No risk of data loss (PostgreSQL is source of truth)
- Easy rollback via git (all changes tracked)

---

## Next Steps

1. **Review this plan** - Confirm removal is desired
2. **Check production database** - Verify `airtable_id` column is unused in production
3. **Execute Phase 1** - Remove unused modules (safest, immediate benefit)
4. **Execute Phase 2** - Update Notice resource (requires migration)
5. **Execute Phase 3** - Clean up configuration
6. **Execute Phase 4** - Update documentation
7. **Verify** - Run all tests and validations
8. **Commit and push** - Verify git push succeeds without `--no-verify`

---

## Related Documents

- `.claude/sessions/DOS.md` - DOS vulnerabilities analysis
- `.claude/sessions/2025-11-23-fix-validation-failures.md` - Original validation fixes
- `priv/repo/migrations/20251022071558_rename_airtable_id_to_case_reference_and_composite_key.exs` - Case migration precedent
