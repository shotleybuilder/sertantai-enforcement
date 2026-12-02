# Plan: Split step 8c, prod pre-flight

**Type:** `ops` · **Session:** resume the pending stub `.claude/sessions/2026-12-01-admin-split-preflight.md` · **Issue:** #18 (step 8c), and brief #44
**Version:** none. The repo has no `.claude/versions/` yet; that's enforcement #43 (roadmap and versioning), a separate session.

## Context

Before the cutover (8d), prod needs a way back, and we need to know the regulators don't block the VPS. The stub's items are (a) a full dump of prod, kept off the server, and a restore test; (b) PITR; (c) a test scrape from the VPS.

What changed since the stub:
- **stack#9 and hub#44 are closed.**
- **Hub#43 is done** in the hub (`e943c7f`), and came back here as brief **#44**: recopy `lib.sh` and `deploy-prod.sh`, then drop the admin stages from `deploy-prod.local.sh`. The issue is still open in the hub.
- **`shared_postgres`** is the stack's `postgres:16-alpine`, with no `archive_mode`. WAL archiving covers the whole cluster and needs a restart, so it belongs to the stack.
- **No split images are on GHCR**, and prod has only the old image.

**Your answers:**
- adopt #44 first;
- brief the stack for PITR, and 8d waits on it;
- (c) is probes with the scrapers' own user agents, not a real scrape.

**Aim:** prod has a checked, off-server dump with a passing restore test; PITR is briefed to the stack; and every regulator answers the VPS at the normal rate with the scrapers' user agents.

## Approach

1. **#44, the recopy:**
   - copy the hub's `devkit/deploy/lib.sh` and `deploy-prod.sh` (`cmp` both);
   - in `deploy-prod.local.sh`, delete `--pull-admin`, `--up-admin`, `--logs-admin` and their `REMOTE_EXTRA` functions, and `check_extra`'s duplicate admin line. Keep `--migrate`, `--electric-restart`, the smoke and the `LOCAL_ARGS` capture (only `--migrate` and `--electric-restart` remain, so check `LOCAL_ARGS` is still needed and drop it if not);
   - in the deployment README and the profile's Deploy section, the new order: `--check-only`, `--pull`, `--backup-db`, `--pin`, `--migrate`, `--up`, `--up admin`, `--smoke`, `--check-only`;
   - check: `~/Desktop/sertantai-hub/devkit/drift.sh --repo sertantai-enforcement` shows DEPLOY PASS.
2. **The PITR brief:** a stack issue (your go). It covers:
   - WAL-G or pgBackRest from `shared_postgres` to the Hetzner Storage Box (§4.4), for the whole cluster;
   - `archive_mode` and `archive_command` (a restart, so a window for the whole fleet);
   - a base backup schedule and retention;
   - a written restore procedure, with one restore test to a scratch instance.

   Enforcement's need: PITR is in place before the admin image writes in prod. The 8d stub gets `depends_on` that issue.
3. **(a) The dump** (your go; prod):
   - `deploy-prod.sh --check-only` (read-only), then `--backup-db`. That writes `~/backups/sertantai_enforcement_prod-<date>.dump` on the server, mode 600, checked with `pg_restore --list`;
   - copy it off the server to `~/backups/sertantai-enforcement/` here (dir 700, file 600), and match the sha256 on both sides.
4. **The restore test** (local; no prod write):
   - restore into a throwaway `postgres:16` container (tmpfs, no volume, as `test-container.sh` does), with `pg_restore --no-owner`, after creating the roles the dump references (or `--no-acl`);
   - compare exact `count(*)` per table, in every schema of the dump, with prod's. Prod's counts are a read-only query over ssh, taken in the same session as the dump (prod is down, so nothing writes between them).
5. **(c) The probes** (your go; read-only ssh, outbound requests from the VPS):
   - one request per regulator source, from the VPS, using the URL and user agent each scraper sends: HSE `convictions` and `notices` APIs with Req's own agent; EA `environment.data.gov.uk`; SEPA; NRW; ORR; MCA and OPSS (gov.uk); CAA; FRA (nfcc);
   - spaced at least as far apart as `scraping/rate_limiter.ex`'s delay;
   - record the status, the bytes, and whether the body has the expected content (JSON or the page marker) rather than a challenge page. Run inline over ssh; nothing is committed as a script.
6. **Docs:**
   - `admin-production-split.md` v1.18 (§6 row 8: 8c as built; the probe results; PITR to the stack);
   - the 8d stub (the dump's name and sha, and PITR's dependency);
   - CHANGELOG Operators (the recopy).

## Scope

- **In:** `scripts/deployment/{lib.sh,deploy-prod.sh,deploy-prod.local.sh,README.md}`, `.claude/session-profile.md` (Deploy), the docs above, and the 8c and 8d session docs.
- **Out:**
  - any prod write beyond the dump file in `~/backups` on the server;
  - a scratch DB in prod;
  - enabling WAL archiving (the stack's);
  - real scrapes, builds, releases and pushes of images;
  - the hub, the stack and auth (briefs only);
  - #38, #42 and #43.
- **Image role:** neither image changes.
- **Cross-service:** the stack (the PITR brief, and a restart of shared Postgres for the whole fleet). The hub can close hub#43 once #44 lands; I'll tell it with a comment, with your go.

## Pass rule (fixed)

1. `cmp` shows `lib.sh` and `deploy-prod.sh` are identical to the hub's masters. `drift.sh` shows DEPLOY PASS. `bash -n deploy-prod.local.sh` passes, and `deploy-prod.sh --help` runs, with no local admin stages left.
2. The dump exists on the server and here, mode 600, with matching sha256 and `pg_restore --list` entries above 0.
3. The restore into the throwaway Postgres completes, and every table's row count matches prod's exactly.
4. Every regulator source answers 2xx with the expected content: no 403, 429 or challenge page.
5. The stack PITR issue is filed (your go), and the 8d stub depends on it.
6. The hooks pass, and `session_index.py --check` is clean.

**The stop.** I come back to you if:
- the dump or the restore fails, or a count differs;
- any probe is blocked. I won't change the user agent or retry around it;
- the server's disk is too low for the dump;
- a step needs a prod write beyond the dump file;
- it reaches 2.5 hours.

## Todos (ops phases)

- ⬜ Prepare: adopt brief #44 (recopy the masters, drop the local admin stages, docs)
- ⬜ Prepare: the stack PITR brief (filed with your go)
- ⬜ Run: (a) `--check-only` and `--backup-db` on prod, copied off the server, sha256 matched — your go
- ⬜ Smoke-test: restore (a) into a throwaway Postgres, row counts matched against prod
- ⬜ Smoke-test: (c) one probe per regulator from the VPS with the scrapers' user agents — your go
- ⬜ Docs: design doc §6 row 8, the 8d stub, CHANGELOG
- ⬜ Close

## Agents

`sertantai:summariser` for long output only. No Fable agents.

## Runs that write or touch prod (each your go)

- The push to GitHub, and closing #44 with a comment on hub#43.
- Filing the stack PITR issue.
- Prod: `--check-only` and the counts query (read-only ssh); `--backup-db` (writes a file in `~/backups` on the server); the scp copy; the probes from the VPS.

## Time box

2.5 hours.
