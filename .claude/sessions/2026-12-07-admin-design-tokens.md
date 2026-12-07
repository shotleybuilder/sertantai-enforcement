---
session: Admin pages on the design kit
type: feature
status: pending
opened: 2026-12-07
plan: none yet
issue: "#50"   # the brief, closed by 2026-12-07-design-kit; this is its follow-up
---

# Session: Admin pages on the design kit (PENDING)

## Problem

`2026-12-07-design-kit` adopted the fleet design kit: both apps sit under the shared header and footer, and the tenant pages are on the `--sx-*` tokens. The admin SPA's pages (`src/routes-admin/`, `src/lib/admin/`) still hold ~1,600 raw Tailwind palette classes, so in dark mode they stay light under the dark header (that session's F3). Jason parked them here (2026-12-07). Until this is done the pre-commit ratchet blocks any admin page that is touched, so editing one means migrating it.

## Todo (draft)

- ⬜ Build: migrate `src/routes-admin/` and `src/lib/admin/` to the tokens, by the `sertantai:frontend-design` class map (the tenant session's converter approach: indigo/blue → brand, 700 text → `-strong`, then a hand review of on-solid, overlays, gradients and the test selectors)
- ⬜ Build: then run `raw-colours.sh` over **all** of `src/` (the hub's `npm run check:colours` form) in pre-commit and CI, instead of staged files only
- ⬜ Docs: write down the admin dev workflow in `docs-dev/DEVELOPMENT_WORKFLOW.md`: the admin SPA (:5179) calls `PUBLIC_API_URL` (:4002), which must be the backend from source (`mix phx.server`, admin role, `AdminStandIn` = `dev-admin`, no login). The stack's dev `enforcement-tenant` container holds :4002 (no admin routes, 404) and `enforcement-admin` on :4012 is a prod build behind `AdminGate` (403 without oauth2-proxy), so stop the tenant container first; the source backend runs Oban's cron against the dev DB
- ⬜ Verify: each admin page in light and dark at 390 px and desktop; Jason's look
- ⬜ Close: changelog, `/sertantai:session-close`

## Dependencies

- ✅ `2026-12-07-design-kit` (the kit, the frames, the ratchet)
