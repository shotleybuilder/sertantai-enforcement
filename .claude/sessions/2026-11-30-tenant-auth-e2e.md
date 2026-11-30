---
session: Tenant auth e2e
type: feature
status: pending
opened: 2026-11-30
issue: "#15"
---

# Session: Tenant auth e2e (PENDING)

## Problem

Enforcement has no browser end-to-end test of the hub sign-in and the session refresh. Step 7 (`2026-11-30-admin-split-tenant-auth`, Finding 7) covers the pieces in Vitest and ExUnit, and checked the whole flow by hand in dev. Jason asked for tests like SIF's (2026-11-30).

SIF's `frontend/e2e/hub-signin.spec.ts` (Playwright, Firefox) does it:
- it seeds a `@test.sertantai.com` user through auth's `/dev/test/seed`;
- it signs in at the hub (:5173) and opens the tile;
- it clears `sertantai_token` and asserts exactly one refresh (200) and a loaded page.

It needs auth from source on :4010 (the auth session owns that port; the Docker auth on :4000 has no `/dev/test` routes) and the hub pointed at it (`sert-hub-start --auth-src`, `E2E_HUB=1`). Enforcement has no Playwright set-up yet; `~/.cache/ms-playwright` has Firefox 1538 and 1543.

## Draft todo

- ⬜ Set up Playwright in `frontend/` (Firefox; `PW_EXECUTABLE_PATH` as SIF does), with `frontend/e2e/helpers.ts` ported (seed and reset users)
- ⬜ Specs:
  - the hub sign-in → the Enforcement tile → `/auth/callback` → `/cases` with rows;
  - the access cookie cleared → one refresh → the page loads;
  - the refresh failing → local data cleared and the hub's `/login`;
  - a signed-out `/` and `/about` making no `/api` call
- ⬜ Coordinate the :4010 window with the auth session; record the run recipe in `frontend/e2e/README.md`
