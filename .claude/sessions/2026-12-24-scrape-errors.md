---
session: Scrape errors and 0.3.2
type: bugfix
status: active
opened: 2026-12-24
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-24; copied to .claude/plans/ at close
depends_on: [2026-12-24-security-floors]
---

# Session: Scrape errors and 0.3.2 (ACTIVE)

## Problem

GlitchTip has 7 open enforcement-backend errors from 0.3.0's scheduled scrapes (2026-12-08 to 2026-12-16):
- **NRW** (86, 87, 88): an empty `AI_ENRICHMENT_PROVIDER` becomes the provider `:""`, and prod has no AI;
- **CAA** (94): `pdftotext` isn't in the image;
- **MCA** (95, ×10): known cases are re-created and logged as errors;
- **HSE raw load** (97, 98): two cases HSE has withdrawn (`case.json.gz` is `null`) are logged as failures.

This is v0.4 Must row 3. Jason, 2026-12-24: NRW falls back to the regex parser when AI is off, and this session releases and deploys 0.3.2.

Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-24.

## Todo

- ✅ Reproduce: a failing test for each cause (AI config and Disabled, NRW without AI, MCA duplicate, HSE withdrawn)
- ✅ Fix: AI off as a state (`runtime.exs` helper, `Client.Disabled`, `enabled?/0`)
- ✅ Fix: NRW regex fallback; MCA duplicate as existing; HSE `:withdrawn`
- ✅ Fix: `poppler-utils` in the image
- ✅ Verify: the profile's Checks; push (your go); CI green
- ✅ Verify: release 0.3.2, build, local check, dev (start gate)
- ✅ Verify: prod (prod gate); `pdftotext` in prod; GlitchTip resolved (your go) — resolving is Jason's, in GlitchTip's UI (the script reads only)
- ⬜ Close: Findings (withdrawn cases), stack told, session close

## Pass rule (fixed)

1. Each cause has a test that fails before its fix and passes after (5 tests or groups).
2. The profile's Checks all pass.
3. 0.3.2 runs healthy in dev, then in prod (the deploy process' checks, Jason's dev and prod checks); `pdftotext -v` runs in the prod admin container.
4. After the deploy, the 7 GlitchTip issues are resolved (marked in GlitchTip, on Jason's go). None returns on the next run of its job; the jobs that run within the session window are checked, and the rest are named for the next session.
5. v0.4 Must row 3 ✅; the withdrawn-case question is in the Findings, with Jason's answer or parked.

**The stop:**
- a fix needs a migration, or a change to a resource's identity or policy;
- the NRW regex parser fails its own fixtures (then it's skip-cleanly, back to Jason);
- `poppler-utils` adds more than 50 MB to the image;
- any deploy step fails;
- 4 hours pass.

## Scope

- **In:**
  - `config/runtime.exs`;
  - `lib/ehs_enforcement/ai/client.ex` and a new `ai/client/disabled.ex`;
  - `scraping/api/nrw_coordinator.ex`;
  - `scraping/mca/mca_prosecution_processor.ex`;
  - `scraping/hse/raw_loader.ex`;
  - `Dockerfile`, `Dockerfile.debug`;
  - their tests;
  - `docs-dev/ai/README.md`, CHANGELOG, this doc and v0.4's row.
- **Out:** turning AI on in prod; archiving withdrawn HSE cases (Jason's question); updating known cases (#41); MCA's 2020 404 (the rest of #28); any `/api` change.
- **Cross-service:** none. The admin image's behaviour changes (both images get `poppler-utils`). Stack's compose is unchanged; stack is told.

## Dependencies

- ✅ `2026-12-24-security-floors` (0.3.1 in prod)

## Runs that write (each Jason's go)

- The pushes to GitHub.
- `release.sh 0.3.2` and the tag.
- The Docker builds and `push.sh`.
- `deploy-dev.sh`.
- Every prod stage.
- Resolving the GlitchTip issues.
- The message to stack.

## Rollback line

- Previous tag: `2026-12-24-93d6700` (0.3.1), tenant and admin, healthy at `--check-only` on 2026-12-24 (pinned and running).
- Command: `./scripts/deployment/deploy-prod.sh --rollback 2026-12-24-93d6700`
- `.env` backup: `.env.bak-2026-12-24-12` (written by `--pin`).
- DB dump: `~/backups/sertantai_enforcement_prod-2026-12-24-1.dump` (59,766,615 bytes, mode 600, 391 entries). 0.3.2 has no migrations, so a rollback needs no restore.
- Dependencies at the start: auth `2026-12-24-cadb388`, up 22 min (healthy; another session restarted it, not this one); oauth2-proxy up 2 weeks.

## Deploy (prod gate: Jason's go, 2026-12-24)

- `push.sh 2026-12-24-f17a407`: both images pushed ✓
- `--check-only`: prod on `2026-12-24-93d6700`, all healthy, `.env` mode 600, disk 58% ✓
- `--pull 2026-12-24-f17a407`: both images, nothing restarted ✓
- `--backup-db`: `sertantai_enforcement_prod-2026-12-24-1.dump`, 59,766,615 bytes, mode 600, 391 entries ✓
- `--pin 2026-12-24-f17a407`: dev runs the tag (both healthy); only `SERTANTAI_ENFORCEMENT_VERSION` changed (backup `.env.bak-2026-12-24-12`) ✓
- `--migrate`: 0 in `workbench`, 0 in `public` ✓ (a new line, "Failed open sctp dynamic library: libsctp.so.1": Finding 8)
- `--up`: tenant up, `/health` 200 ✓
- `--up admin`: admin up, `/health` 200 ✓
- `build-frontend.sh` (0.3.2, source maps uploaded), then `deploy-frontend.sh`; `--check-only` OK, `https://enforcement.sertantai.com/` 200 ✓

## Verify

- `--smoke`: exit 0, every line ✓ (both healthy, tenant `/health` 0.3.2 matches the label, admin 403 without the gate's headers, the site 200).
- Final `--check-only`: tenant and admin on `2026-12-24-f17a407`, healthy, 0.3.2; auth untouched (`2026-12-24-cadb388`, up 25 min against 22 before); oauth2-proxy up 2 weeks.
- In the prod admin: `pdftotext` 22.12.0 runs, and `AI.Client.enabled?()` is false.
- Jason's own prod check: not checked (remote on mobile; Jason, 2026-12-24: "the tests should carry it").
- GlitchTip at 22:55 UTC: the 7 still open, none seen since 2026-12-16. `glitchtip.sh` has a read token only, so resolving them is Jason's, in GlitchTip's UI.
- `load_hse_raw` on 0.3.2, 23:20 UTC: "Scheduled job hse_raw completed", no error logged; GlitchTip at 23:22: no new event on the 7 (counts unchanged).
- The jobs' next runs: `load_hse_raw` hourly at :20 (checked above); `weekly_scrape_nrw` Tue 2026-12-29 05:00; `monthly_scrape_caa` and `monthly_scrape_mca` 2027-01-15 (06:00, 08:00). Those three are for the next session to check.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Info | tests | The 9 new tests failed first, with the prod messages: "HSE raw load: cases/4837287 failed: {:ok, nil}", "MCA: Failed to create case … has already been taken", and no `provider_module/1` or `Client.Disabled`. All 47 in the four files pass after the fixes. | Fixed | this session |
| 2 | Low | `mca_prosecution_processor.ex` | Deviation from the plan: `Agencies.Mca` already counts an `Ash.Error.Invalid` duplicate as existing (`cases_exist_total`), and an existing test expects `{:error, _}`. So the processor keeps its return and only stops logging a duplicate as an error (it uses `HSE.CaseProcessor.duplicate_error?/1`, as CAA, ORR and OPSS already do). | Accepted | this session |
| 3 | Low | `AI.Client` | The plan said an unknown provider "raises at boot". It raises at the first AI call (`provider_module/1`), naming the setting: config stays a string, so nothing is decided at boot. | Accepted | this session |
| 4 | Info | `Dockerfile` | `poppler-utils` adds 41.5 MB with its recommends and 28.1 MB without; `pdftotext` 22.12.0 runs without them (measured on `bookworm-20261218-slim`). It's installed with `--no-install-recommends`, under the 50 MB stop. `test-container.sh` checks `pdftotext -v` in the admin image. | Fixed | this session |
| 6 | Info | checks | All the profile's Checks pass on `c86d83cc`: admin 1,457 passed (243 skipped), tenant 96, frontend 503; compile, format, credo, codegen, dialyzer, sobelow, deps-audit and both builds. Credo's alias order and nesting depth, and a dialyzer filter for `client.ex` that the new `get_client/0` no longer needs, were fixed first. | Fixed | `c86d83cc` |
| 7 | Info | start gate | Jason's go, 2026-12-24. Pushed (pre-push green); `release.sh 0.3.2` (`f17a4071`, tag v0.3.2); CI green on `f17a4071`. Built `2026-12-24-f17a407`: admin 332 MB, tenant 331 MB (0.3.1: 296 and 295, so +36 MB). `test-container.sh`: 21 ✓, 0 FAIL, including `pdftotext`. `deploy-dev.sh`: dev DB dumped (391 entries), 0 migrations in both schemas, both containers healthy, `/health` 0.3.2, 401 and 403 as expected. In the dev admin, `pdftotext` 22.12.0 runs, and `AI.Client` is `Disabled` (`enabled?` false): dev runs the prod config with the blank provider, the prod case. | Fixed | `f17a4071` |
| 8 | Low | images | `bin/migrate` on 0.3.2 prints "[UNIX-ESSIO] Failed open sctp dynamic library: libsctp.so.1": Erlang 29.2 probing for the optional SCTP library, which the runner image doesn't have. Nothing uses SCTP and the migration ran. Not fixed (installing `libsctp1` only quiets it). | Parked | — |
| 5 | Question | HSE raw load | HSE has withdrawn cases 4837287 and 4831449 (their current body is `null`). The loader now skips them, so our copies stay as they were. Should a withdrawn HSE case or notice be archived here too? Jason, 2026-12-24: park it for now; only 2 cases are affected. | Parked | — |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
