---
session: Admin Split Deploy Tooling
type: ops
status: pending
opened: 2026-12-01
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-gate]
enables: [2026-12-01-admin-split-cutover]
---

# Session: Admin Split Deploy Tooling (PENDING)

## Problem

Split step 8b (#18, `admin-production-split.md` §6 row 8, item (j)). Today's `scripts/deployment/deploy-prod.sh` deploys the pre-split single container. The cutover (8d) needs the fleet's shared `deploy-prod.sh` with a `deploy-prod.conf` for two containers (tenant, admin), dev containers with `deploy-dev.sh` (`DEV_*_CTR` in `deploy.conf`), a `frontend/.env.production` (`PUBLIC_HUB_URL`, `PUBLIC_HUB_API_URL`, `VITE_SENTRY_DSN`) and a source-map upload for the static tenant build. Since 8a the admin SPA is in the admin image, so `deploy-frontend.sh` and `build-frontend.sh` rsync only the tenant build. Also #38: stream the release draft, checks and Publish reads before the admin container gets a memory limit (peak 4.3 GB in dev).

## Todo (draft)

- ⬜ Prepare: the hub's `devkit/deploy/deploy-prod.sh` and `deploy-prod.conf.example`; the stack compose's current enforcement services (read only)
- ⬜ Run: `deploy-prod.conf` (two backends, the stage order, the version variable, the smoke); retire the old `deploy-prod.sh`
- ⬜ Run: dev containers and `deploy-dev.sh`; `DEV_*_CTR`
- ⬜ Run: `frontend/.env.production`, source maps; the tenant-only rsync
- ⬜ Run: #38 streaming, with the memory measured again
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
