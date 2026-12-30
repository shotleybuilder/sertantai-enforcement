---
session: Tenant auth e2e
type: feature
status: closed
opened: 2026-11-30
closed: 2026-12-30
version: "0.4"
issue: "#53"
plan: .claude/plans/tenant-auth-e2e.md
outcome: success
summary: >
  Enforcement adopts the fleet e2e standard (drift E2E PASS): Playwright 1.65.2, the three fleet copies,
  hub-signin, access and screens specs. 16 of 16 pass on Firefox against auth on :4010, and the users
  are reset by prefix. The run found a double hub refresh when page-load 401s straddle one refresh;
  fixed in authFetch (fe8502bd).
decisions:
  - what: Stub the hub's refresh in the browser instead of running the hub against :4010
    why: "signIn sets no refresh cookie; the stub tests enforcement's own refresh and retry"
    result: The refresh specs run without the hub
  - what: Fix authFetch rather than loosen the spec (Jason, 2026-12-30)
    why: The extra refresh is real app behaviour the spec caught
    result: refreshCount/0; a 401 on a request sent before a finished refresh just retries
lessons:
  - "Single-flight refresh isn't enough: a 401 can land just after the shared refresh finished; compare a refresh count from before the send"
  - "Auth's seed takes owner, admin or member; viewer is an app role only (apps: {app: 'viewer'})"
artifacts:
  - frontend/playwright.config.ts
  - frontend/e2e/
  - frontend/src/lib/auth/refresh.ts
  - frontend/src/lib/auth/client.ts
  - frontend/src/lib/auth/client.test.ts
---

# Session: Tenant auth e2e (CLOSED)

## Problem

Enforcement has no browser end-to-end test of the hub sign-in and the session refresh. Step 7 (`2026-11-30-admin-split-tenant-auth`, Finding 7) covers the pieces in Vitest and ExUnit, and checked the whole flow by hand in dev. Jason asked for tests like SIF's (2026-11-30).

SIF's `frontend/e2e/hub-signin.spec.ts` (Playwright, Firefox) does it:
- it seeds a `@test.sertantai.com` user through auth's `/dev/test/seed`;
- it signs in at the hub (:5173) and opens the tile;
- it clears `sertantai_token` and asserts exactly one refresh (200) and a loaded page.

It needs auth from source on :4010 (the auth session owns that port; the Docker auth on :4000 has no `/dev/test` routes) and the hub pointed at it (`sert-hub-start --auth-src`, `E2E_HUB=1`). Enforcement has no Playwright set-up yet; `~/.cache/ms-playwright` has Firefox 1538 and 1543.

A first run exists (2026-12-06, `2026-12-01-sveltekit-3-vite-8` Finding 17): six Playwright specs against auth on :4010, run from the scratchpad with SIF's node_modules. The recipe:
- a tenant-role dev backend on a spare port (`ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/dev_tenant PORT=4022 SERTANTAI_AUTH_URL=http://localhost:4010 mix phx.server`), because :4002 is the stack's container;
- the tenant Vite with `PUBLIC_API_URL` pointing at that backend;
- prefix `enforcement-e2e-`, one reset at the end of the run (auth's rule: the hub's suite shares :4010);
- a `waitUntil: 'networkidle'` per navigation, because Firefox reports aborted dev-module imports as page errors.

Resumed 2026-12-30 with #53 (the fleet e2e standard), plan approved by Jason 2026-12-30 (`~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`). Originally opened under #15 (split step 7).

## Aim

Enforcement adopts the fleet e2e standard (drift E2E PASS), and its Playwright specs prove the hub sign-in, the session refresh and the screens, on Firefox against auth on :4010.

## Scope

- **In:** `frontend/package.json` and its lock; `frontend/playwright.config.ts`; `frontend/e2e/` (the copies, helpers, three specs, README); `frontend/tsconfig.json` (and eslint or prettier if needed); CLAUDE.md.
- **Out:** app code (a bug becomes a Finding, and I ask); per-app roles (parked); e2e in CI; the admin SPA; the hub's UI sign-in.
- **Image role:** tenant (specs only, no image change). **Cross-service:** auth :4010 (its session told); the hub's #53 proof.

## Pass rule

1. drift E2E PASS.
2. The frontend checks pass with `e2e/` included: format, lint, check, check:admin, test:run, both builds.
3. `npx playwright test` passes on Playwright's Firefox (no `PW_EXECUTABLE_PATH`) against auth on :4010: all three specs.
4. `reset()` returns `[]` for `enforcement-e2e-` after the run.
5. The `e2e/sertantai/` copies are byte-identical to the masters.

**The stop:** auth :4010 unavailable, or its session objects; an app bug and not the test; the refresh needs auth behaviour :4010 lacks; half the time box (2.5 h).

## Todo

- ✅ Build: Playwright pin 1.65.2, `sync.sh` copies, `playwright.config.ts`, tsconfig/eslint for `e2e/`
- ✅ Build: `e2e/helpers.ts`; `hub-signin.spec.ts` (sign-in, one refresh, refresh failure)
- ✅ Build: `access.spec.ts` (signed out, no token 401, each role) and `screens.spec.ts`
- ✅ Build: `e2e/README.md` (the run recipe), `test:e2e` script, CLAUDE.md line
- ✅ Verify: drift E2E PASS; the frontend checks
- ✅ Verify: the run against auth :4010 (Jason's go; auth session told), users reset
- ✅ Close: `/sertantai:session-close`; on Jason's go, push and the #53 comment and close

## Runs that write

Commits by path. Jason's go: the auth-session message and auth on :4010; the tenant backend on :4022 and restarting my Vite on :5174; the push; the #53 comment and close. No dev DB writes.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | Enforcement checks the JWT but no per-app role. Any signed-in hub user reads, and `NoAccess.svelte` is unused. | Parked: a product question for Jason | — |
| 2 | `sync.sh enforcement --apply` also wrote the design kit's `gridlite-theme.css` (DESIGN drift, #52). | Removed (untracked, my run); it belongs to #52 | — |
| 3 | The layout loads `/api/session` on every page, by design ("loading never redirects"), so a signed-out public page makes that one call. The draft's "no `/api` call" is now "only `/api/session`". | Take | `access.spec.ts` |
| 4 | A real refresh needs the hub (:4006) pointed at auth :4010, and `signIn` sets no refresh cookie. So the refresh is stubbed in the browser (`stubRefresh`), testing enforcement's single refresh and retry; the hub's own refresh is in the hub's suite. | Take | `helpers.ts` |
| 5 | The first run had 14 of 16 passing. Viewer: auth seeds only owner, admin or member, and viewer is an app role. | Fixed (test) | `480cf9ca` |
| 6 | **App:** two hub refreshes on a page load. `/api/agencies` and `/api/session` went out together; the second 401 landed after the single-flight refresh had finished, so it started another (trace: 401 at 619 ms, refresh done at 627 ms, the second 401 at 640 ms). | Jason chose to fix authFetch | `fe8502bd` (Vitest fails without it) |

## Parking

- Should enforcement require an app role (`apps.enforcement`) and show `NoAccess`? A product decision; it stays parked here (Jason).
- On Jason's go: the push; the #53 comment and close (the hub's proof).

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

Enforcement meets the fleet e2e standard, and the specs found and fixed one app issue (`4b264c80`, `fe8502bd`, `480cf9ca`).

Pass rule:
1. **PASS.** `drift.sh --repo enforcement`: E2E PASS.
2. **PASS.** All the frontend checks pass: format, lint (0 errors), check, check:admin, test:run (554), build and build:admin.
3. **PASS.** `npx playwright test`: 16 of 16 on Playwright's Firefox, with no `PW_EXECUTABLE_PATH`, against auth from source on :4010 (started and stopped by auth's session), the tenant backend on :4022 and Vite on :5174. The refresh spec passed 5 of 5 repeats after the fix.
4. **PASS.** `/dev/test/orgs?matching=enforcement-e2e-` returns `{"orgs":[]}` after the run, and auth's session confirmed it.
5. **PASS.** The three `e2e/sertantai/` copies are byte-identical to `devkit/e2e/` (`cmp`).

My servers on :4022 and :5174 are stopped. The old Vite (bi9h5vrdu) was stopped for the run and isn't restarted.

Docs: `frontend/e2e/README.md` (the recipe) and CLAUDE.md (the E2E line). Changelog: Fixed, for other apps (the single hub refresh). Cross-service: the hub's #53 proof (Parking).
