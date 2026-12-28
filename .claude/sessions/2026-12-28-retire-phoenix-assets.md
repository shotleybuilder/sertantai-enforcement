---
session: Retire the Phoenix asset pipeline
type: feature
status: pending
opened: 2026-12-28
version: "0.4"
plan: none yet
---

# Session: Retire the Phoenix asset pipeline (PENDING)

## Problem

Enforcement still runs Phoenix's asset pipeline from its LiveView days: `assets/` (`css/app.css`, `js/app.js`, `vendor/alpine.js`, `vendor/topbar.js`, `tailwind.config.js`), the hex `tailwind` (Tailwind 3.4.3) and `esbuild` packages, the `assets.*` aliases in `mix.exs`, the dev watchers in `config/dev.exs`, and `RUN mix assets.deploy` in the `Dockerfile`. Only `root.html.heex` (which links `/assets/app.css` and `/assets/app.js`) and the error pages use it. The UI is the SvelteKit frontend, which gets Tailwind from npm.

On 2026-12-28 the pipeline stopped the 0.3.8 build: tailwind 0.2.4 pinned TLS depth 2, and GitHub's chain is now four deep (`2026-12-28-deploy-038` Finding 1, worked around by tailwind 0.5.3 in `9e52329e`). No other fleet app has this pipeline. Jason, 2026-12-28: do this before the 0.3.8 prod deploy, which is suspended until then.

## Todo (draft)

- ⬜ Explore: what still renders through `root.html.heex` and `ErrorHTML` in each image (the 404 and 500 pages, any admin or tenant HTML route, `/dev/*`), and whether any of it needs `app.js` (Alpine, topbar) or Tailwind classes
- ⬜ Build: the HTML that's left gets a small static stylesheet (or none) under `priv/static`; drop the `app.js` link
- ⬜ Build: remove `assets/`, the `tailwind` and `esbuild` deps (and `heroicons` if unused), the `assets.*` aliases, the dev watchers, `config :tailwind`/`:esbuild`, and the `Dockerfile`'s asset steps (keep `phx.digest` if the admin SPA needs it)
- ⬜ Verify: all checks, both roles; `build.sh --force-unreleased` and `test-container.sh` pass; the error pages render in both images
- ⬜ Close: changelog (operators: no GitHub download in the build); `/sertantai:session-close`; resume `2026-12-28-deploy-038` (a new build, since HEAD moves)
