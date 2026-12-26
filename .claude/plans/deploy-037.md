# Plan: deploy 0.3.7 (scrape fixes, offender agencies, the agencies report)

**Type:** `ops` · **Slug:** `2026-12-26-deploy-037`
**Aim:** ship 0.3.7 to dev and then prod; then run prod's data steps (the #34 prune and the bad FRA dates) and publish the result in a release.
**Version:** `"0.4"`. Every row shipping here is already ✅ for the code, and this deploy puts them live. No new row. It also does the pending `2026-12-26-prod-prune-offender-agencies` (folded in, per the batch-deploys rule), which closes as done here.

## Context

- **Prod** runs `2026-12-26-e453fbf` (0.3.6). That is the rollback tag; the opening `--check-only` confirms it.
- **Shipping since `v0.3.6`:** 9 code commits.
  - `17a00672` the Agency Performance report (tenant frontend);
  - `b7eed019` #34 (scrapers and `Offender :remove_agency`, `OffenderAgencies.prune/1`);
  - `50a0eaec` #27, `e9504fbb` #32, `80a3b031` #28;
  - `ab431211` and `9f0d22e4` #67;
  - `330c9f71` #29;
  - `1c419348` (a test only).

  CI is green on `bea79736`. HEAD `b6842917` adds docs only.
- **No migrations:** `priv/repo/migrations` and `priv/resource_snapshots` are unchanged since `v0.3.6`, so there's no `--migrate`.
- **The frontend changed** (`/reports`, `/reports/agencies`), so `build-frontend.sh` and `deploy-frontend.sh` run.
- **0.3.7** (your call): a patch. The report is a small addition; 0.4.0 waits for #31.
- **Prod data steps,** after both containers are healthy on the tag (a third gate, data). All run by `ssh sertantai-hz`:
  - reads use `docker exec shared_postgres psql` on `sertantai_enforcement_prod`, `workbench`;
  - writes use `docker exec sertantai_enforcement_admin /app/bin/ehs_enforcement rpc '…'`, in the running admin node, so the Repo, policies and actors are live.
  - **#34:** count the stale pairs and the no-record offenders (the parent session's SQL). Then `OffenderAgencies.prune(actor: Actor.system("ops:prune_offender_agencies"), dry_run: true)` and compare. Then the real run. Then the check SQL at 0.
  - **#32:** count the FRA notices with a notice or compliance year before 2000. Archive each with `Ash.destroy`, as `Actor.system("ops:fra-bad-dates")`. Then the SQL at 0.
  - **A release (you chose rpc):** `Releases.draft/1`, then `Releases.run_checks/2`, as `Actor.system("ops:deploy-037")`. If every check passes, it auto-approves and publishes. A warning holds it for you to approve in `/admin/releases`; a block is the stop.
  - The prod `--backup-db` dump, taken before `--pin`, is the restore point for these writes too.

## Todos

- Prepare (start gate): `release.sh 0.3.7`; push the commit and tag; CI green on it; `build.sh`, `test-container.sh`
- Prepare: `deploy-dev.sh <tag>`, then `--check` (your dev check, or recorded as not tested)
- Prepare (prod gate): `push.sh <tag>`; `--check-only` → the rollback line in the doc
- Run: `--pull <tag>`, `--backup-db`, `--pin <tag>` (no `--migrate`: none pending)
- Run: `--up`, `--up admin`, `build-frontend.sh`, `deploy-frontend.sh`
- Smoke-test: `--smoke`, final `--check-only`
- Run (data gate): the #34 prune (dry run, then real), the FRA archive, the release by rpc; the check SQL at 0
- Close: /sertantai:session-close (the prune stub closed as done; comment on #34)

## Pass rule (fixed)

1. `build.sh` gives a tag on clean, pushed, CI-green `main`, labelled 0.3.7.
2. `test-container.sh` ends `LOCAL CHECK PASS`.
3. The tag runs healthy in dev (`deploy-dev.sh --check`), and you've tested it there (or it's recorded as not tested).
4. `push.sh` pushes both images (tenant, admin).
5. The final `--check-only`: tenant and admin are healthy on the new tag, version 0.3.7. Auth, the hub and Postgres are untouched.
6. `--smoke` passes. It has no JWKS kid check (parked since 8d); the outcome records that.
7. Prod data, read-only SQL after the writes:
   - 0 stale offender-agency pairs and 0 live offenders with no live records in `workbench`;
   - 0 live FRA notices with a year before 2000;
   - the release is published (or held for your approval, recorded as such).
8. Your own prod check (`/reports/agencies`) passes, or it's recorded as not checked.

**The stop:**
- a refused gate;
- a FAIL in the local check;
- dev is unhealthy;
- a failed `--up` (or its auto-rollback);
- a smoke FAIL after one retry;
- an unhealthy dependency;
- any sign of a pending migration;
- the prune's dry-run counts more than 10% off the read-only SQL;
- `rpc` can't reach the admin node (no fallback to `eval`, which would start a second app with Oban);
- an archive fails for a reason other than live children;
- a release check that blocks;
- anything outside the stage would be recreated.

## Scope

- **In:**
  - the release commit and tag; both role images; the dev and prod deploy; the tenant static frontend;
  - the prod `workbench` data steps above, and one release.
- **Out:**
  - code changes;
  - auth, the hub and the stack;
  - any env change (no `--set-env`);
  - dev data (already cleaned in its sessions).
- **Image role:** both are rebuilt. The admin image carries the scraper fixes, #29 and the prune; the tenant image carries the report.
- **Cross-service:** none.

## Agents

`sertantai:summariser` for long output (the local check, logs), if needed.

## Runs that write

- **The start gate (your go):**
  - `release.sh 0.3.7` and the push of the commit and tag;
  - `build.sh`, `test-container.sh`;
  - `deploy-dev.sh <tag>` (the dev DB dump, the `.env.dev` pin, the dev containers; no migration).
- **The prod gate (your go, with your dev check):**
  - `push.sh`;
  - `--pull`, `--backup-db`, `--pin`, `--up`, `--up admin`;
  - `build-frontend.sh`, `deploy-frontend.sh`, `--smoke`.
- **The data gate (your go, after the smoke):**
  - the prune (dry run, then real);
  - the FRA archives;
  - the release draft and checks (and its auto-publish).
- The gates cover the pushes of the session doc's commits. Under rule 10, the doc is stashed around `build.sh`.

## Time box

2 hours.

## Verification

Every stage is followed by its check from the process table.
- **The end check:** the final `--check-only` shows both containers on the tag at 0.3.7, with auth untouched.
- **The data:** the check SQL at 0 after the writes.
- **The release:** published, its `published` counts consistent.
- **What's left for you:** opening `/reports/agencies` in prod.
