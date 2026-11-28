---
session: Retire Legacy LiveViews
type: feature
status: pending
opened: 2026-11-28
---

# Session: Retire Legacy LiveViews (PENDING)

## Problem

The Svelte frontend replaced the Phoenix LiveViews. `frontend/src/routes/` has `offenders`, `legislation`, `agencies`, `reports`, `about`, `docs`, `privacy`, `terms`, `support` and `contact`, and prod nginx never routes browser paths to Phoenix. Jason, 2026-11-28: "this app doesn't use LiveView".

The LiveView layer is still compiled into both images:
- about 26 files in `lib/ehs_enforcement_web/live/`, plus the components they use;
- 9 test files in `test/ehs_enforcement_web/live/`;
- the `live_session :public` and `:admin` blocks in the admin router.

It accounts for about 39 of the ~110 compile warnings (#19), and for all the verified-route warnings in the tenant build. Found in admin split step 1 (`2026-11-28-admin-split-role-switch`, Findings 2–3).

## Draft todo

- ⬜ Check each LiveView has a Svelte equivalent. **Gap:** `/reports/offenders` (`ReportsLive.Offenders`) has no Svelte page, so decide with Jason whether to drop it or port it
- ⬜ Check nothing else uses the LiveView components (`components/`, `core_components.ex`), the layouts or `PageController`
- ⬜ Remove the LiveViews, their tests and the router's `live_session` blocks. Decide what the admin browser scope keeps (the GitHub auth routes until step 4)
- ⬜ Decide whether the LiveView socket stays in `endpoint.ex` (it stays while `/auth/*` and the admin LiveDashboard need it). Stack nginx `/live/` is a step 8 note
- ⬜ Verify: both roles compile with fewer warnings, and both test legs pass
