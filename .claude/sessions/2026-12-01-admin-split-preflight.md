---
session: Admin Split Prod Preflight
type: ops
status: closed
opened: 2026-12-01
closed: 2026-12-02
plan: .claude/plans/admin-split-preflight.md   # approved 2026-12-02
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-gate, 2026-12-01-admin-split-deploy-tooling]
enables: [2026-12-01-admin-split-cutover, 2026-12-02-hse-from-prod]
outcome: partial
summary: >
  Split step 8c. Adopted brief #44 (the masters' admin backend). Both prod
  DBs are dumped, copied off the server and restore-tested with every row
  count matched; prod's data turned out to be in the legacy
  ehs_enforcement_prod. PITR went to the stack (stack#10). Eight of nine
  regulators answer the VPS; HSE refuses it (403), parked to its own session.
decisions:
  - what: Adopt brief #44 in 8c, before the dump
    why: the dump runs the master's --backup-db
    result: lib.sh and deploy-prod.sh recopied; three local admin stages deleted
  - what: PITR goes to the stack as a brief
    why: WAL archiving covers the whole shared_postgres cluster and needs a restart
    result: "stack#10; 8d waits on it"
  - what: Probes with the scrapers' own user agents, not a real scrape
    why: no split image on GHCR yet, and the risk is the VPS being blocked
    result: one GET per regulator, 3 s apart
  - what: Dump both prod DBs
    why: the configured DB is empty; the data is in the legacy ehs_enforcement_prod
    result: both restore-tested; the data source goes to 8d
  - what: HSE's block gets its own session, and 8d depends on it
    why: the main source can't be scraped from prod
    result: 2026-12-02-hse-from-prod
lessons:
  - "Check what a prod DB holds before planning its dump: the configured DB was empty and the data was in a legacy one"
  - "A challenge-page grep needs care: 'recaptcha' appears in ordinary page markup"
artifacts:
  - scripts/deployment/{lib.sh,deploy-prod.sh,deploy-prod.local.sh,deploy-prod.conf,deploy.conf,README.md}
  - lib/ehs_enforcement/scraping/caa/*.ex
  - docs-dev/architecture/admin-production-split.md (v1.18)
  - .claude/session-profile.md, CHANGELOG.md
---

# Session: Admin Split Prod Preflight (CLOSED)

## Problem

Split step 8c (#18, `admin-production-split.md` §6 row 8, items (a)–(c)). Before the cutover, prod needs a way back, and we need to know the regulators don't block the VPS. This session also takes brief #44: hub#43's second backend is in the master deploy scripts, so the copies here are recopied first. Every prod step is Jason's go.

**Aim:** prod has a checked, off-server dump with a passing restore test; PITR is briefed to the stack; and every regulator answers the VPS at the normal rate with the scrapers' user agents.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-02.

**Decisions (Jason, at planning):**
- adopt #44 first;
- PITR goes to the stack as a brief, and 8d waits on it. `shared_postgres` has no `archive_mode`; WAL archiving covers the whole cluster and needs a restart;
- (c) is probes from the VPS with the scrapers' own user agents, not a real scrape. The split images aren't on GHCR yet.

## Todo

- ✅ Prepare: adopt brief #44 (recopy the masters, drop the local admin stages, docs)
- ✅ Prepare: the stack PITR brief (filed with your go)
- ✅ Run: (a) `--check-only` and `--backup-db` on prod, copied off the server, sha256 matched — your go
- ✅ Smoke-test: restore (a) into a throwaway Postgres, row counts matched against prod
- ✅ Smoke-test: (c) one probe per regulator from the VPS with the scrapers' user agents — your go
- ✅ Docs: design doc §6 row 8, the 8d stub, CHANGELOG
- ✅ Close

## Pass rule (fixed)

1. `cmp` shows `lib.sh` and `deploy-prod.sh` are identical to the hub's masters. `drift.sh` shows DEPLOY PASS. `bash -n deploy-prod.local.sh` passes, and `deploy-prod.sh --help` runs, with no local admin stages left.
2. The dump exists on the server and here, mode 600, with matching sha256 and `pg_restore --list` entries above 0.
3. The restore into the throwaway Postgres completes, and every table's row count matches prod's exactly.
4. Every regulator source answers 2xx with the expected content: no 403, 429 or challenge page.
5. The stack PITR issue is filed (Jason's go), and the 8d stub depends on it.
6. The hooks pass, and `session_index.py --check` is clean.

**The stop.** Back to Jason if:
- the dump or the restore fails, or a count differs;
- any probe is blocked (no user-agent change and no retry around it);
- the server's disk is too low for the dump;
- a step needs a prod write beyond the dump file;
- it reaches 2.5 hours.

## Scope

- **In:** `scripts/deployment/{lib.sh,deploy-prod.sh,deploy-prod.local.sh,README.md}`, `.claude/session-profile.md` (Deploy), `admin-production-split.md`, CHANGELOG, and the 8c and 8d session docs.
- **Out:**
  - any prod write beyond the dump file in `~/backups` on the server;
  - a scratch DB in prod;
  - enabling WAL archiving (the stack's);
  - real scrapes, image builds, releases and pushes;
  - the hub, the stack and auth (briefs only);
  - #38, #42 and #43.
- **Image role:** neither image changes.
- **Cross-service:** the stack (the PITR brief, and a restart of shared Postgres for the whole fleet). Hub#43 can close once #44 lands.

## Runs that write or touch prod (each Jason's go)

- The push to GitHub; closing #44 and commenting on hub#43.
- Filing the stack PITR issue.
- Prod: `--check-only` and the counts query (read-only ssh); `--backup-db` (a file in `~/backups` on the server); the scp copy; the probes from the VPS.

## Outcome

**Partial.** Every todo is done, and five of the six pass-rule lines pass; line 4 fails on HSE, which is parked to its own session.

Commits: `de4ad893` (doc), `cb13b6ae` (#44), `ed08d9ee` (the check fix), `5073ff1e` (CAA), `bd8f1700` (the design doc), `1cac027c` (session docs) and this close.

**Pass rule:**
1. **PASS:** `cmp` shows `lib.sh` and `deploy-prod.sh` identical to the hub's masters; `drift.sh --repo enforcement` DEPLOY PASS; `bash -n` is clean; `--help` lists only `--migrate` and `--electric-restart`, and `--pull-admin` is an unknown stage.
2. **PASS:** both dumps are on the server and here, mode 600, sha256 matched:
   - `sertantai_enforcement_prod-2026-12-02.dump`: 115,056 bytes, 228 entries, `2b419e36…5c4d`;
   - `ehs_enforcement_prod-2026-12-02.dump`: 791 MB, 215 entries, `19c1a343…b194`.
3. **PASS:** both restore into a throwaway `postgres:16` (no network, tmpfs, `--rm`), with every table's count matching prod: 30 tables and 680 rows; 27 tables and 3,881,798 rows (474 s).
4. **FAIL (parked):** EA, SEPA, NRW, ORR, MCA, OPSS, CAA and FRA all PASS. HSE `convictions` and `notices` answer 403 (Finding 4, `2026-12-02-hse-from-prod`).
5. **PASS:** stack#10 is filed, and the 8d stub notes it.
6. **PASS:** the hooks passed on every commit (pre-push at the push), and `session_index.py --check` is clean.

**Findings:**
- fixed: 2, 5, 6;
- triaged to 8d: 3 (prod's data source and the legacy app);
- parked: 4 (its own session);
- out of scope: 1 (briefs #42 and #43).

**Docs:**
- `admin-production-split.md` v1.18 (header, §6 row 8: 8c as built, the rollback line);
- the deployment README and the profile's Deploy section (the master's admin backend);
- CHANGELOG (Operators);
- the 8d stub ("From 8c", `depends_on` the HSE session).

**Cross-service:** stack#10 (PITR). Hub#43 is adopted here, so the hub can close it.

**Knowledge:** deploy: enforcement's prod data is in the legacy `ehs_enforcement_prod` (with the legacy `ehs_enforcement_app` still up), not `sertantai_enforcement_prod`; HSE's Azure Front Door refuses the Hetzner VPS. For a hub session to fold into the deploy note.

## Parking list

- HSE refuses the VPS → session `2026-12-02-hse-from-prod` (pending); 8d depends on it.

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Note | devkit drift | `drift.sh --repo enforcement`: INDEX DRIFT (the hub's `session_index.py` reads the roadmaps, `e34bf73`), VERSIONS BEHIND:3, ROADMAP MISSING. All three belong to briefs #42 and #43, not to 8c | Out of scope | Briefs #42 and #43 |
| 2 | Minor | `deploy-prod.local.sh` `check_extra` | With no admin container, `--check-only` prints "tenant and admin run different tags" | Fixed | `ed08d9ee`: it compares only when the admin runs |
| 3 | **Major** | prod, `shared_postgres` | `sertantai_enforcement_prod` (which the new app, `deploy-prod.conf` and the design's rollback line name) holds **no data**: 30 tables, 0 rows except `oban_jobs` (614) and `schema_migrations` (66); 12 MB. The data is in `ehs_enforcement_prod` (8.7 GB; 6288 cases and 40190 notices; newest case inserted 2025-10-22), used by the legacy `ehs_enforcement_app` (image `ehs-enforcement:latest`), **up 9 months**. Dump (a)'s target and 8d's data source need Jason's decision | Stop: back to Jason. He chose to dump both | Both dumped and restore-tested (Outcome). The data source and the legacy app go to 8d: the 8d stub's "From 8c" block and design doc v1.18 |
| 4 | **Major** | HSE, from the VPS | `convictions.hse.gov.uk/api` and `notices.hse.gov.uk/api` answer **403** to the VPS (Azure Front Door: "The request is blocked"), over IPv4 and IPv6, with the scraper's own agent (`req/0.7.5`). The same request from a home connection gets 200, so it's the address range, not the agent. Prod can't scrape HSE | Stop: back to Jason. He chose the IPv4/IPv6 check, which ruled out the protocol. Parked (Jason): its own session, and 8d depends on it | `2026-12-02-hse-from-prod` |
| 5 | Note | `caa/caa_undertaking_scraper.ex` | CAA's undertakings page moved: `/our-work/about-us/enforcement/…` now 301s to `/about-us/the-civil-aviation-authority/enforcement/…`. Req follows it; the old URL still works. The prosecutions page moved the same way | Fixed (Jason: fix now) | `5073ff1e`: the scrapers' and processors' URLs; 80 CAA tests pass |
| 6 | Note | the probe script | Two false alarms on the first run: MCA's 404 (my URL; the scraper uses the collection page, which gives 200) and CAA's "challenge" (a `load-recaptcha` CSS class) | Fixed | Re-probed: both PASS |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
