# Plan review (round 3): docs-dev/architecture/admin-production-split.md v0.4

- **Reviewer:** `plan-reviewer` (Fable), fresh context, given only the doc path.
- **Standard:** `.claude/review-standards/plan.md`.
- **Date:** 2026-11-28. **Commit reviewed:** 557e2bfd.
- **Triage:** in the session doc, Findings 18–26.
- **Verified by the main session:**
  - there's no `Breach` or `Violation` module in `lib/`;
  - `metrics.ex` refresh destroys every row;
  - no call in `lib/` passes `tenant:`, out of about 222 `Ash.*` call sites.

### 1. Release draft rule doesn't fit the tables or its own holds — Blocker
- **Where:** §4.4 steps 1 and 5; §4.3 tree.
- **Finding:**
  - `breaches` has no `updated_at`; its snapshot has `inserted_at` only.
  - `metrics` deletions are never published. The refresh hard-deletes every row (`metrics.ex:322-325`), and metrics isn't archival.
  - Rows held past the watermark are lost when a hold is cleared by hand, because their `updated_at` is now below the watermark. Step 5 claims the opposite.
  - A re-scrape bumps `updated_at`, which lifts the hold on the same bad data.
- **Fix:** decide the change-tracking rule per table, how metrics reach `published`, and how held rows re-enter a draft regardless of the watermark.

### 2. Breach and Violation resources don't exist — Blocker
- **Where:** §4.3, §4.4, §4.6.
- **Finding:** there are no such modules, only stale snapshots.
- **Fix:** create the resources or drop the tables. If they're dropped, move them to the legacy list.

### 3. How `tenant:` reaches every Ash call is undecided — Major
- **Where:** §4.3; §6 step 3.
- **Finding:** there are about 238 `Ash.*` call sites and none passes `tenant:`. Scrapers, Oban jobs and AshOban triggers don't go through a plug. No mechanism is named, and no spike criterion tests one.
- **Fix:** name the mechanism for web requests, jobs and triggers. Add it to the step 2 criteria and to step 3's files.

### 4. Raw SQL and Electric shapes break when the tables move — Major
- **Where:** §4.3; §6 step 3.
- **Finding:**
  - `metrics.ex:480-786` uses unqualified table names.
  - `offender.ex:324,331` calls `Repo.update_all` on `"cases"` and `"notices"`.
  - The frontend asks Electric for unqualified shapes (`sync-*.ts`, `sync.ts:77,170,263`).
  - `gatekeeper_controller.ex:81` has no `offences`.
  - `ci.yml:76` runs `mix ecto.migrate` only.
- **Fix:** add these files to step 3. Decide between schema-qualified names and a `search_path` per role.

### 5. Moving the existing tables is not proven — Major
- **Where:** §4.3; spike criterion 2.
- **Finding:** `CREATE TABLE … (LIKE … INCLUDING ALL)` doesn't copy foreign keys. Nothing says how the hand-made tables are reconciled with the generated tenant migrations and each schema's migration record. The spike tests only a fresh DB.
- **Fix:** add a spike criterion that runs the move on a copy with data and compares the constraints. State how the generated migrations are marked as applied.

### 6. Tenant browser pipeline still reads local users — Major
- **Where:** §4.3; §4.2.
- **Finding:** the static pages run in `live_session :public` with an `AshAuthentication.Phoenix.LiveSession` on mount (`router.ex:86-89,113-118`). `Consent.Plug` uses `user_id_key: :current_user` (`:28-31`). Between steps 3 and 7, the tenant role can't read `workbench.users`.
- **Fix:** say what replaces both in the tenant variant, and in which step.

### 7. Release checks have unset parameters and unnamed tests — Major
- **Where:** §4.4 step 2; §6 step 6.
- **Finding:** the list of allowed field changes and the sample size are undefined. These tests are missing:
  - auto-approve;
  - a warn hold;
  - a re-hash mismatch;
  - rolling back a release that isn't the newest;
  - clearing a hold.
- **Fix:** define the list and the sample size, and name the tests.

### 8. Decision source is outside the repo — Major
- **Where:** §7.
- **Finding:** the doc cites `~/.claude/plans/sharded-noodling-fox.md`, which isn't in the repo.
- **Fix:** record the decision in the doc or the session doc.

### 9. Stale references — Nit
- **Where:** §4.2, §4.3, §6 step 8.
- **Finding:**
  - "§7 q2" should now be q1;
  - the script lives at `frontend/scripts/check-crawlable.sh`;
  - step 3 bundles six changes.
- **Fix:** correct the references, give the path, and consider splitting step 3.
