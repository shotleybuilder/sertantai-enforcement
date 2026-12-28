# Plan: Retire the Phoenix asset pipeline (resumes the pending stub `2026-12-28-retire-phoenix-assets`)

**Type:** `feature` · **Version:** `"0.4"`, the Must row "Retire the Phoenix asset pipeline" (added 2026-12-28)
**Aim:** remove Phoenix's dead layout and asset pipeline, so the image build has no Tailwind or esbuild download and no second Tailwind version.

## Context

On 2026-12-28 the 0.3.8 build failed. The tailwind hex package downloads its binary from GitHub, and its TLS depth pin can't verify GitHub's longer chain (`2026-12-28-deploy-038` Finding 1). Updating to tailwind 0.5.3 (`9e52329e`) got it building. You asked for the pipeline to go before prod; the deploy is suspended until then.

**What exploring found: nothing renders through it.**
- `root.html.heex` (the layout: `app.css`, `app.js`, the cookie-consent modal) is applied only by the `:browser` pipeline's `put_root_layout`.
- The `:browser` routes don't render HTML:
  - `PageController.home` redirects to `/admin/releases`;
  - `ConsentController.create` redirects;
  - the dev-only `/dev/mailbox` is Swoosh's own page.
- `ErrorHTML.render/2` is plain text (`status_message_from_template`), with no layout.
- `app.html.heex` (208 lines) and `CoreComponents` (160 lines) are LiveView leftovers. Nothing outside `components/` uses them; only `html_helpers` imports them (`lib/ehs_enforcement_web.ex`).
- `priv/static` tracks old `phx.digest` output (the hashed favicon, logo and robots files, plus `.gz` copies) next to the originals.
- The admin SPA is served from `priv/static/admin` by its own `Plug.Static` plus `AdminSpa`, so it doesn't need `phx.digest`.
- `/consent`: no one posts to it once the modal is gone, but you chose to keep it (2026-12-28). It's parked as a finding.

## Approach

1. **Remove the HTML layer:**
   - delete `components/layouts/root.html.heex`, `components/layouts/app.html.heex` and `components/core_components.ex`;
   - `layouts.ex` either goes, or stays as an empty module if `:html`'s `layouts:` option needs it (the compile decides);
   - `html_helpers` loses the `CoreComponents` and `ConsentModal` imports and the LiveView `JS` alias;
   - the `:browser` pipeline loses `put_root_layout`;
   - `ErrorHTML` and `ErrorJSON` stay.
2. **Remove the asset pipeline:**
   - delete `assets/` (`css/app.css`, `js/app.js`, `vendor/alpine.js`, `vendor/topbar.js`, `tailwind.config.js`);
   - remove `:tailwind`, `:esbuild` and `:heroicons` (a git dep fetched from GitHub) from `mix.exs`, with `mix deps.unlock --unused`;
   - remove the `assets.setup`, `assets.build` and `assets.deploy` aliases, and `assets.*` from `setup`;
   - remove `config :esbuild` and `config :tailwind` (`config/config.exs`), the watchers (`config/dev.exs`), and any `live_reload` patterns for `priv/static/assets`.
3. **Docker:**
   - in `Dockerfile` and `Dockerfile.debug`, replace `COPY assets` and `RUN mix assets.deploy` with `COPY priv priv` alone;
   - drop `cache_static_manifest` from `config/prod.exs` (no `phx.digest` means no manifest);
   - remove `assets` from `.dockerignore` if it's named there;
   - `static_paths/0` loses `assets` and `fonts`.
4. **`priv/static`:** delete the tracked digest copies (`*-<hash>.*` and `*.gz`). Keep `favicon.ico`, `robots.txt` and `images/logo.svg` if something still links them (checked during the build).
5. **Docs:** CLAUDE.md (the LiveView line and "Asset Management": `mix assets.build` and `assets.deploy` are gone), `docs-dev/` mentions of the asset commands, `test/support/role_routes.ex` if it lists anything removed. CHANGELOG (operators): the image build no longer downloads Tailwind or esbuild.

## Scope

- **In:**
  - `lib/ehs_enforcement_web.ex`, `router.ex` (`:browser`), `components/`, `endpoint.ex`/`static_paths` only if needed;
  - `mix.exs`, `mix.lock`;
  - `config/{config,dev,prod}.exs`;
  - `assets/`, `priv/static`'s digest files;
  - `Dockerfile`, `Dockerfile.debug`, `.dockerignore`;
  - CLAUDE.md, `docs-dev/`, CHANGELOG.
- **Out:**
  - `/consent`, `ConsentController` and the Consent domain (kept; you decided 2026-12-28);
  - the Svelte frontend;
  - any `/api` route.
- **Image role:** both (the shared web module and the Dockerfile). The admin's `/` redirect and the SPA serving are unchanged.
- **Cross-service:** none.

## Pass rule

1. `assets/` is gone. `mix.lock` has no `tailwind`, `esbuild` or `heroicons`. No `assets.deploy` in either Dockerfile.
2. All the profile's checks pass: both roles, compile, format, credo, codegen, Dialyzer, Sobelow, the audit, and every frontend check.
3. `build.sh --force-unreleased` builds both images, and `test-container.sh` on that tag passes with no FAIL.
4. In the built image (local check):
   - the admin's `/` still redirects (302 to `/admin/releases`, behind the stand-in or gate as the check allows);
   - an unknown HTML path gives the plain 404 text;
   - the admin SPA's `/_app/...` assets still serve.

**The stop:**
- something does render through the root layout after all, such as a test or route that needs it;
- removing `heroicons` or `CoreComponents` breaks something outside `components/`;
- the admin SPA serving depends on `phx.digest`;
- the time box at half.

## Todos

- Build: remove the HTML layer (layouts, CoreComponents, `html_helpers`, `put_root_layout`); compile
- Build: remove the asset pipeline (`assets/`, tailwind/esbuild/heroicons, aliases, config, watchers, `cache_static_manifest`, digest files)
- Build: Dockerfiles and `.dockerignore`
- Verify: all checks, both roles
- Verify: `build.sh --force-unreleased`, `test-container.sh`, the image checks (redirect, 404, SPA assets)
- Build: CLAUDE.md, `docs-dev/`, CHANGELOG
- Close: `/sertantai:session-close`; resume `2026-12-28-deploy-038` (a new build, since HEAD moves)

## Agents

`sertantai:summariser` for long output. No review agents.

## Runs that write

- Commits by path.
- The local images from `build.sh --force-unreleased` and `test-container.sh`'s throwaway containers (both local only).
- **Your go:** the push.
- No DB writes, no dev deploy here (the deploy session does that), no GHCR.

## Time box

1.5 hours.

## Verification

- `mix compile --warnings-as-errors` after each removal step.
- The full checks in both roles.
- `build.sh --force-unreleased`, then `test-container.sh <tag>`.
- In a throwaway run of the admin image: `curl` `/`, an unknown path, and an `/_app/` file.
