---
session: Small Dependency Floors
type: ops
status: pending
opened: 2026-12-01
---

# Session: Small Dependency Floors (PENDING)

## Problem

The hub's `devkit/drift.sh` (VERSIONS BEHIND:5, 2026-12-01) puts two small bumps under the fleet's floors (`devkit/versions/floors.conf`):
- mix `jose` 1.11.10 → at least 1.11.13 (`mix.lock`; JWT verification for tenant auth, step 7);
- npm `devalue` 5.5.0 → at least 5.9.3 (`frontend/package-lock.json`; a SvelteKit dependency, so it may need an override until the SvelteKit 3 upgrade).

The other three (SvelteKit, Vite, echarts) are the `2026-12-01-sveltekit-3-vite-8` session.

## Todo (draft, to plan)

- ⬜ Prepare: the changelogs; whether `devalue` can move without SvelteKit
- ⬜ Run: `mix deps.update jose`; the `devalue` bump or override
- ⬜ Smoke-test: the tenant auth tests and both frontend builds; the profile's Checks
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
