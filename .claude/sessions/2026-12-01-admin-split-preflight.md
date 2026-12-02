---
session: Admin Split Prod Preflight
type: ops
status: active
opened: 2026-12-01
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-02
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-gate, 2026-12-01-admin-split-deploy-tooling]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Admin Split Prod Preflight (ACTIVE)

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
- ⬜ Close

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

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Note | devkit drift | `drift.sh --repo enforcement`: INDEX DRIFT (the hub's `session_index.py` reads the roadmaps, `e34bf73`), VERSIONS BEHIND:3, ROADMAP MISSING. All three belong to briefs #42 and #43, not to 8c | Out of scope | Briefs #42 and #43 |
| 2 | Minor | `deploy-prod.local.sh` `check_extra` | With no admin container, `--check-only` prints "tenant and admin run different tags" | Fixed | `ed08d9ee`: it compares only when the admin runs |
| 3 | **Major** | prod, `shared_postgres` | `sertantai_enforcement_prod` (which the new app, `deploy-prod.conf` and the design's rollback line name) holds **no data**: 30 tables, 0 rows except `oban_jobs` (614) and `schema_migrations` (66); 12 MB. The data is in `ehs_enforcement_prod` (8.7 GB; 6288 cases and 40190 notices; newest case inserted 2025-10-22), used by the legacy `ehs_enforcement_app` (image `ehs-enforcement:latest`), **up 9 months**. Dump (a)'s target and 8d's data source need Jason's decision | Stop: back to Jason. He chose to dump both | Both dumped and restore-tested (Outcome). The data source and the legacy app go to 8d: the 8d stub's "From 8c" block and design doc v1.18 |
| 4 | **Major** | HSE, from the VPS | `convictions.hse.gov.uk/api` and `notices.hse.gov.uk/api` answer **403** to the VPS (Azure Front Door: "The request is blocked"), over IPv4 and IPv6, with the scraper's own agent (`req/0.7.5`). The same request from a home connection gets 200, so it's the address range, not the agent. Prod can't scrape HSE | Stop: back to Jason. He chose the IPv4/IPv6 check, which ruled out the protocol | |
| 5 | Note | `caa/caa_undertaking_scraper.ex` | CAA's undertakings page moved: `/our-work/about-us/enforcement/…` now 301s to `/about-us/the-civil-aviation-authority/enforcement/…`. Req follows it; the old URL still works | Noted | |
| 6 | Note | the probe script | Two false alarms on the first run: MCA's 404 (my URL; the scraper uses the collection page, which gives 200) and CAA's "challenge" (a `load-recaptcha` CSS class) | Fixed | Re-probed: both PASS |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
