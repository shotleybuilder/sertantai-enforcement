---
session: Retire the Phoenix asset pipeline
type: feature
status: closed
opened: 2026-12-28
closed: 2026-12-28
version: "0.4"
plan: .claude/plans/retire-phoenix-assets.md   # approved 2026-12-28
outcome: success
summary: >
  Phoenix's asset pipeline and layouts are gone (3ca39d99): assets/, the hex tailwind, esbuild and heroicons,
  the assets.* aliases and watchers, the layouts and CoreComponents, the digest files, Dockerfile.debug and the
  Dockerfile's assets.deploy. Both images build with no GitHub download; the local check passes; the admin's
  redirect, plain 404 and SPA assets unchanged.
decisions:
  - what: keep /consent and ConsentController
    why: Jason, 2026-12-28
    result: kept; Finding 1 parked
  - what: delete Dockerfile.debug rather than edit it
    why: no script uses it; it lacked ENFORCEMENT_ROLE and the admin SPA stage, so it no longer built, and its only extra steps debugged the asset build
    result: deleted
artifacts:
  - .claude/sessions/2026-12-28-retire-phoenix-assets.md
  - .claude/plans/retire-phoenix-assets.md
---

# Session: Retire the Phoenix asset pipeline (CLOSED)

## Problem

Enforcement still runs Phoenix's asset pipeline from its LiveView days (`assets/`, the hex `tailwind` and `esbuild`, `heroicons`, the `assets.*` aliases, the dev watchers, `RUN mix assets.deploy`). Nothing renders through it: the `:browser` routes redirect and the error pages are plain text. On 2026-12-28 it stopped the 0.3.8 build (`2026-12-28-deploy-038` Finding 1; tailwind 0.5.3 in `9e52329e` got it building). Jason: do this before the 0.3.8 prod deploy, which is suspended until then. `/consent` stays (Jason, 2026-12-28).
Plan: `~/.claude/plans/synchronous-weaving-quokka-of-a2431ce3-10e2-4c23-9f36-decbca72e5a9.md`, approved 2026-12-28.

## Todo

- ✅ Build: remove the HTML layer (layouts, CoreComponents, `html_helpers`, `put_root_layout`); compile
- ✅ Build: remove the asset pipeline (`assets/`, tailwind/esbuild/heroicons, aliases, config, watchers, `cache_static_manifest`, digest files)
- ✅ Build: Dockerfiles and `.dockerignore`
- ✅ Verify: all checks, both roles
- ✅ Verify: `build.sh --force-unreleased`, `test-container.sh`, the image checks (redirect, 404, SPA assets)
- ✅ Build: CLAUDE.md, `docs-dev/`, CHANGELOG
- ✅ Close: `/sertantai:session-close`; resume `2026-12-28-deploy-038` (a new build, since HEAD moves)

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
| 2 | Low | `mix.lock` | `mix deps.unlock --check-unused` lists `:number`, an unused lock entry from before this session. | Dropped here: out of scope, a one-line `mix deps.unlock number` in any later deps session | |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|

## Outcome

**Success.** `3ca39d99` removes Phoenix's asset pipeline and layouts; the image build downloads nothing from GitHub.

Pass rule:
1. PASS: `assets/` is gone; `mix.lock` has no `tailwind`, `esbuild` or `heroicons` (0 matches); neither Dockerfile runs `assets.deploy` (`Dockerfile.debug` deleted).
2. PASS: compile, format, credo, codegen; admin 1,659 passed, tenant 225 passed (as before); Dialyzer, Sobelow, the audit. The frontend is unchanged (its checks ran at CI 52377399207; the pre-push runs them again).
3. PASS: `build.sh --force-unreleased`: `2026-12-28-2198f1d-unreleased`, both images, no tailwind/esbuild/heroicons in the log, advisories clear. `test-container.sh`: 21 ✓, no FAIL.
4. PASS: in the admin image (`--keep`): `/` 302 to `/admin/releases`; `/no-such-page` "Not Found" 404; `/_app/immutable/entry/payload.*.js` 200 `text/javascript`; `/robots.txt` and `/favicon.ico` 200; `/assets/app.css` 404 (gone, as meant). The kept containers and network removed.

- **Findings:** 1 parked (`/consent`), 1 dropped (`:number`).
- **Docs:** CLAUDE.md (Assets, the LiveView and Tailwind lines, the Ash floor), `docs-dev/GETTING_STARTED.md`, `docs-dev/TROUBLESHOOTING.md`.
- **Changelog:** Unreleased › Removed (operators).
- **Next:** resume `2026-12-28-deploy-038` with a new build from the pushed HEAD.
