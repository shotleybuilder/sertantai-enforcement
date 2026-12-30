---
session: Tenant auth e2e
type: feature
status: active
opened: 2026-11-30
version: "0.4"
issue: "#53"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md
---

# Session: Tenant auth e2e (ACTIVE)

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
- ⬜ Verify: the run against auth :4010 (Jason's go; auth session told), users reset
- ⬜ Close: `/sertantai:session-close`; on Jason's go, push and the #53 comment and close

## Runs that write

Commits by path. Jason's go: the auth-session message and auth on :4010; the tenant backend on :4022 and restarting my Vite on :5174; the push; the #53 comment and close. No dev DB writes.

## Findings

| # | Finding | Triage | Fix |
|---|---|---|---|
| 1 | Enforcement checks the JWT but no per-app role. Any signed-in hub user reads, and `NoAccess.svelte` is unused. | Parked: a product question for Jason | — |
| 2 | `sync.sh enforcement --apply` also wrote the design kit's `gridlite-theme.css` (DESIGN drift, #52). | Removed (untracked, my run); it belongs to #52 | — |
| 3 | The layout loads `/api/session` on every page, by design ("loading never redirects"), so a signed-out public page makes that one call. The draft's "no `/api` call" is now "only `/api/session`". | Take | `access.spec.ts` |
| 4 | A real refresh needs the hub (:4006) pointed at auth :4010, and `signIn` sets no refresh cookie. So the refresh is stubbed in the browser (`stubRefresh`), testing enforcement's single refresh and retry; the hub's own refresh is in the hub's suite. | Take | `helpers.ts` |

## Parking

- Should enforcement require an app role (`apps.enforcement`) and show `NoAccess`? A product decision.

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
