---
session: Retire the Phoenix asset pipeline
type: feature
status: active
opened: 2026-12-28
version: "0.4"
plan: ~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md   # approved 2026-12-28
---

# Session: Retire the Phoenix asset pipeline (ACTIVE)

## Problem

Enforcement still runs Phoenix's asset pipeline from its LiveView days (`assets/`, the hex `tailwind` and `esbuild`, `heroicons`, the `assets.*` aliases, the dev watchers, `RUN mix assets.deploy`). Nothing renders through it: the `:browser` routes redirect and the error pages are plain text. On 2026-12-28 it stopped the 0.3.8 build (`2026-12-28-deploy-038` Finding 1; tailwind 0.5.3 in `9e52329e` got it building). Jason: do this before the 0.3.8 prod deploy, which is suspended until then. `/consent` stays (Jason, 2026-12-28).
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-28.

## Todo

- ⬜ Build: remove the HTML layer (layouts, CoreComponents, `html_helpers`, `put_root_layout`); compile
- ⬜ Build: remove the asset pipeline (`assets/`, tailwind/esbuild/heroicons, aliases, config, watchers, `cache_static_manifest`, digest files)
- ⬜ Build: Dockerfiles and `.dockerignore`
- ⬜ Verify: all checks, both roles
- ⬜ Verify: `build.sh --force-unreleased`, `test-container.sh`, the image checks (redirect, 404, SPA assets)
- ⬜ Build: CLAUDE.md, `docs-dev/`, CHANGELOG
- ⬜ Close: `/sertantai:session-close`; resume `2026-12-28-deploy-038` (a new build, since HEAD moves)

## Pass rule (fixed)

1. `assets/` is gone; `mix.lock` has no `tailwind`, `esbuild` or `heroicons`; no `assets.deploy` in either Dockerfile.
2. All the profile's checks pass (both roles, compile, format, credo, codegen, Dialyzer, Sobelow, the audit, every frontend check).
3. `build.sh --force-unreleased` builds both images; `test-container.sh` on that tag passes, no FAIL.
4. In the built image: the admin's `/` still redirects; an unknown HTML path gives the plain 404 text; the admin SPA's `/_app/...` assets still serve.

**The stop:** something renders through the root layout after all; removing `heroicons` or `CoreComponents` breaks something outside `components/`; the admin SPA serving depends on `phx.digest`; the time box (1.5 h) at half.

## Scope

- **In:** `lib/ehs_enforcement_web.ex`, `router.ex` (`:browser`), `components/`, `static_paths`; `mix.exs`, `mix.lock`; `config/{config,dev,prod}.exs`; `assets/`, `priv/static` digest files; `Dockerfile`, `Dockerfile.debug`, `.dockerignore`; CLAUDE.md, `docs-dev/`, CHANGELOG.
- **Out:** `/consent`, `ConsentController`, the Consent domain; the Svelte frontend; any `/api` route.
- **Image role:** both.
- **Cross-service:** none.

## Dependencies

- `2026-12-28-deploy-038` (suspended): resumes after this, with a new build.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Low | `router.ex` `/consent`, `ConsentController` | Once the root layout's consent modal is gone, nothing posts to the admin's `POST /consent`. | Kept (Jason, 2026-12-28); parked for a later look at consent in the admin | |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
