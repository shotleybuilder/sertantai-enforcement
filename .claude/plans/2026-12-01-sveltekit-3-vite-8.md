# Plan: Dependabot highs (#48), via the SvelteKit 3 / Vite 8 upgrade

**Type:** feature (a security-driven upgrade) · **Title:** SvelteKit 3 and Vite 8 (resumes the pending `2026-12-01-sveltekit-3-vite-8` session; it gains #48 as its driver)

## Context

Dependabot was turned on fleet-wide today; issue **#48** lists 25 open alerts here, 3 high:

| Alert | Manifest | Package | Fix needs |
|---|---|---|---|
| 25 | root `package-lock.json` | source-map-js 1.2.1 | 1.2.2 |
| 17 | `frontend/package-lock.json` | @sveltejs/kit 2.70.4 | **3.1.1** (range `>=2.42 <=3.1.0`; no 2.x fix) |
| 8 | `frontend/package-lock.json` | vite 5.4.21 (launch-editor) | 6.4.4 / 7.3.7 / 8.3.3 |

Findings that shape the plan:
- The **root `package.json`/`package-lock.json` is a stray** from 2025-11-24 (only `svelte-table-kit ^0.1.0`; the frontend has its own `^0.6.0`). Nothing builds from it: the Dockerfile works in `/frontend`, CI's `npm ci` runs in `frontend/`. Deleting both files clears alert 25 and the six root-manifest svelte mediums (19–24).
- **Kit 3.1.1 peers:** `vite ^8.0.12`, `svelte ^5.57.1`, `typescript ^6`, `@sveltejs/vite-plugin-svelte ^7`, node ≥22.17 (we have 26). adapter-static 4 peers on Kit 3. vitest 4.1 accepts vite 8. So the Kit high **is** the pending session's work (Kit 3 + Vite 8 + TS 6 + vite-plugin-svelte 7); a Vite-only bump to 6.4.4 would clear one high but be thrown away. One upgrade, done once.
- `echarts` 5 → 6 (medium alert 6) is also in the pending session; it goes in as its own commit, after the Kit/Vite one.
- Other mediums/lows in `frontend/` (minimatch, postcss-selector-parser, esbuild, cookie, vite's) are transitive and should fall out of the upgrade plus a lock refresh.

**Version:** none — the repo has no `.claude/versions/` (adopting the roadmap is devkit brief #43, not taken here). Serves #48 and the #42 VERSIONS floors (Kit 3.1.1, Vite 8.3.3, echarts 6.1.0).

Open hub briefs (Jason decides; not taken here): #47 Ash advisory round 2 (ash 3.39.1, ash_sql 0.9.1, yaml_elixir 2.13.0); #43 roadmap; #42 version baseline (this session covers its frontend rows). GlitchTip: 0 open in both projects.

## Scope

**In**
- Delete root `package.json` and `package-lock.json` (and the untracked root `node_modules/` locally).
- `frontend/package.json` + lock: `@sveltejs/kit ^3.1.1`, `@sveltejs/adapter-static ^4`, `@sveltejs/vite-plugin-svelte ^7`, `vite ^8.3.3`, `typescript ^6`, `svelte` ≥5.57.1, then `echarts ^6.1.0`; whatever peers follow (svelte-check, vitest, `@tailwindcss/vite`, mdsvex, eslint-plugin-svelte, Sentry's Vite plugin), only as far as needed.
- Code/config fixes the migration guides force: `frontend/svelte.config.js` (two-role config, mdsvex, adapter options, prerender), `frontend/vite.config.ts`, `$app/*` imports, `/reports` echarts usage, test setup.
- Remaining frontend mediums/lows via a lock refresh / `npm audit fix` (non-breaking only).

**Out:** backend deps (#47), Svelte 4→runes migration of components, any `/api` route or response change, Dockerfile node version (already 26).

**Image roles:** both — the tenant static build (`build/`, rsync) and the admin SPA (built inside the admin image). **Cross-service:** none expected (hub sign-in and `authFetch` cookie flow unchanged; verify in dev). No stack/nginx change.

## Todos (Build / Test / Verify / Close)

1. Build: delete the stray root `package.json`/`package-lock.json`; confirm alerts 19–25 are the root manifest's only.
2. Build: read the SvelteKit 3, Vite 6→8, vite-plugin-svelte 7, adapter-static 4 and TS 6 migration notes; list what breaks here (in Findings).
3. Build: upgrade Kit 3 + Vite 8 + plugin 7 + adapter 4 + TS 6 together; fix config and code until `check`, `check:admin` and both builds pass.
4. Build: echarts 6 on its own commit; fix `/reports` charts.
5. Build: lock refresh / non-breaking `npm audit fix`; `npm audit` shows no high or critical.
6. Test: all frontend checks + the `check:prerender` / crawlable check; backend checks untouched but the pre-push hook runs them.
7. Verify in dev: tenant (5174) and admin (5179) apps, `/reports` charts, a tenant table load and the hub sign-in.
8. Close: comment on #48 with what cleared; Dependabot re-scan after push.

## Pass rule
- `npm audit` in `frontend/` reports 0 high and 0 critical; no root manifest remains.
- After the push (Jason's go), Dependabot shows **0 open high/critical** alerts for this repo.
- All profile frontend checks pass: `format:check`, `lint` (0 errors), `check`, `check:admin`, `test:run`, `build`, `build:admin`; plus `check:prerender`.
- Dev smoke: both apps load, `/reports` renders its charts, one tenant table loads through `authFetch`.

**The stop:** back to Jason if (a) a dependency we rely on (svelte-table-kit, tanstack-table-8-svelte-5, mdsvex, Sentry) has no Kit 3 / Vite 8 compatible release; (b) Kit 3 breaks the two-role build or prerendering beyond a config fix; (c) two honest attempts fail on the same error (offer the debugger); (d) the time box runs out. Fallback at a stop: ship todo 1 + Vite-only within Kit 2 isn't possible for Kit's high, so we'd park the Kit high with a note on #48.

## Agents
- `sertantai:summariser` (Haiku) for long check/build/audit output. No Fable agents unless Jason asks.

## Runs that write (each Jason's go; approving the plan doesn't give it)
- `git push` to main (triggers the pre-push hook and the Dependabot rescan).
- Comment/close on GitHub #48.
- No migrations, no dev DB writes, no image builds or deploys in this session (release at the next deploy).

## Time box
One working session (~3 h). The echarts step is the first to park if time runs short.

## Verification
From `frontend/`: `npm audit --audit-level=high`, `npm run format:check && npm run lint && npm run check && npm run check:admin && npm run test:run && npm run build && npm run build:admin`, then `check:prerender`. Dev: `./scripts/development/sert-enf-start`, open the tenant and admin apps, `/reports`, a table page. After push: `gh api repos/:owner/:repo/dependabot/alerts --jq '[.[]|select(.state=="open" and (.security_advisory.severity=="high" or .security_advisory.severity=="critical"))]|length'` → 0.
