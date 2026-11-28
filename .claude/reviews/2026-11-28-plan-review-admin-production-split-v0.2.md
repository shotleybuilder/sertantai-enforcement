# Plan review (round 2): docs-dev/architecture/admin-production-split.md v0.2

- **Reviewer:** `plan-reviewer` (Fable), fresh context, given only the doc path.
- **Standard:** `.claude/review-standards/plan.md`.
- **Date:** 2026-11-28. **Commit reviewed:** aa1d30e0.
- **Triage:** in the session doc, Findings 10–17.
- **Verified by the main session:**
  - `consent/storage.ex` does save to the DB for signed-in users;
  - there are 0 `deleted_at` hits in `lib/` and the snapshots;
  - `Repo.all_tenants/0` raises.

### 1. Soft deletes assumed, not designed — Blocker
- **Where:** §4.4 step 1; §6 step 3.
- **Finding:** there's no `deleted_at` anywhere in `lib/` or `priv/resource_snapshots/`, and deletes are hard today:
  - `case.ex:204` uses `defaults([:read, :update, :destroy])`;
  - `duplicates_controller.ex:49` calls `Ash.destroy`;
  - `DELETE /api/agencies/:id` (`router.ex:209`).

  The doc doesn't name the tables, the changes to the destroy actions, or the read filter. No step owns it.
- **Fix:** decide the tombstone design (which tables, the action changes, the read filter, whether `published` carries the column) and assign it to a step.

### 2. Table inventory incomplete; consent contradicts the code — Blocker
- **Where:** §4.3.
- **Finding:**
  - **Consent:** `consent_settings.ex` is an AshPostgres resource wired into the `:browser` pipeline (`router.ex:28-31`), and `consent/storage.ex` syncs consent to the DB.
  - **The tenant's `:browser` pipeline:** `load_current_user` (`router.ex:26`) reads `users` and `tokens`, which sit in `workbench`, where the tenant role has no rights.
  - **Tables with no schema assigned:** `breaches`, `violations`, `consent_settings`, `case_processing_logs`, `ea_case_processing_logs`, `hse_page_processing_logs`, `ehs_sync_*`, `sync_*`, `simple_sync_sessions`.
- **Fix:** place every snapshot table in a schema, or mark it dropped. Say what the tenant `:browser` pipeline does without access to `workbench`.

### 3. Release batch isn't frozen; rollback republishes — Blocker
- **Where:** §4.4 steps 1, 4 and 5.
- **Finding:**
  - The batch is "rows changed since the watermark" while scraping keeps running. Nothing fixes the rows or their content between the checks, the approval and the Publish, so what gets published may not be what was checked.
  - After a rollback, the bad rows are still in `workbench` above the watermark, and the next draft collects them again.
- **Fix:** decide how a batch is pinned (ids plus a version or hash captured at draft), and what a rollback does to the watermark and the offending rows.

### 4. Admin policies and actors belong to no step — Major
- **Where:** §4.6 requirement 3; §6 step 6.
- **Finding:**
  - The doc says only `User` has policies, yet no step adds policies to the admin resources or `actor:` to the admin calls.
  - Step 3's approval records "the admin gate's actor", which doesn't exist until step 6.
- **Fix:** add the resources and controllers to a step, and say what step 3 uses as the actor before step 6.

### 5. Step order and unlisted write runs — Major
- **Where:** §6 steps 3, 4, 5 and 8.
- **Finding:**
  - Step 3 writes `routes-admin/releases`, but step 5 creates `src/routes-admin/`.
  - Step 3 adds migrations, and step 4 drops the `set_current_org_id` DB function (`20251120085618_add_rls_tenant_context.exs:36`). Both are marked as needing no go.
  - Step 8 doesn't list the prod `SET SCHEMA` migration, creating the prod roles, or the pre-cutover dump its rollback depends on.
- **Fix:** reorder steps 3 and 5. Mark each migration run as needing Jason's go, and itemise step 8's prod writes.

### 6. Multitenancy spike has no decision point — Major
- **Where:** §4.3; §6 step 2.
- **Finding:**
  - `repo.ex:11` raises in `all_tenants/0`.
  - `release.ex` `migrate/0` runs only standard migrations, with no tenant-migration path (`deploy-prod.sh:374` calls it).
  - The spike and the build share one step, with no pass criteria and no stop before the fallback is chosen.
  - Electric needs table ownership, but `enforcement_electric` gets only `SELECT` plus the publication.
- **Fix:** make the spike its own step, with pass and fail criteria and a stop. Add `release.ex` and `repo.ex` to it, and settle Electric's grants.

### 7. Tenant-role test run undefined — Major
- **Where:** §4.1; §6 step 1.
- **Finding:** `ci.yml:79` runs a single `mix test`. The doc doesn't say:
  - how the suite runs under `tenant`, or which tests it excludes (the tag);
  - what the default is when `ENFORCEMENT_ROLE` is unset.

  `ci.yml` isn't in step 1's files.
- **Fix:** name the mechanism, and add the file.

### 8. Route table gaps — Nit
- **Where:** §4.2.
- **Finding:**
  - `GET /api/offences/:id` (`router.ex:238`) and `/home` (`:84`) are missing.
  - The "retired" range should be `:98-110`, not `:98-118`.
  - Outside the standard: `ROUTING_ARCHITECTURE.md:140` says `enforcement.sertantai.com`, but `runtime.exs` uses `ehs-enforcement.sertantai.com`.
- **Fix:** correct the rows.
