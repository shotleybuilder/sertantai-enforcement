# Plan: Tenant auth e2e (resume pending `2026-11-30-tenant-auth-e2e`, now with #53)

**Type:** `feature` · **Version:** `"0.4"`, the Should row for #53 with the tenant-auth e2e (`.claude/versions/v0.4.md`)
**Aim:** enforcement adopts the fleet e2e standard (drift E2E PASS), and its Playwright specs prove the hub sign-in, the session refresh and the screens, all passing on Firefox against auth on :4010.

## Context

- **#53 (the hub, 2026-12-09):** the e2e standard, `sertantai-hub/devkit/e2e/README.md`.
  - One exact pin: `@playwright/test` 1.65.2 (`pin.conf`).
  - Playwright's own Firefox, with no `PW_EXECUTABLE_PATH`.
  - Three copies in `frontend/e2e/sertantai/`: `config.ts`, `auth.ts` and `screens.ts`.
  - `playwright.config.ts` is `sertantaiConfig({ port })`.
  - The three specs every app keeps: `hub-signin`, `access` and `screens`.
  - The proof wanted back: drift E2E PASS, and a passing run against auth on :4010, with the users reset by prefix.
- **The pending session** (`2026-11-30-tenant-auth-e2e`) wants the same flows. That's the hub sign-in to `/cases` with rows, a cleared access cookie giving exactly one refresh, a failed refresh going to the hub's `/login`, and signed-out `/` and `/about` making no `/api` call. A first run on 2026-12-06 worked from the scratchpad, with SIF's node_modules. Its recipe:
  - a tenant backend on :4022 with `SERTANTAI_AUTH_URL=http://localhost:4010`;
  - Vite with `PUBLIC_API_URL` set to that backend;
  - prefix `enforcement-e2e-`;
  - a `networkidle` wait per navigation (Firefox reports aborted dev imports as page errors).
- **State now:**
  - `frontend/` has no Playwright and no `e2e/`;
  - `tsconfig.json`'s `include` is `["src", "tests", "*"]`, so `e2e` must be added;
  - `browsers.sh --check` shows every 1.65.2 build installed;
  - nothing listens on :4010 or :4022;
  - the hub runs on :5173 and :4006, but the specs don't need it: `signIn` sets the cookie and opens `/auth/callback` itself;
  - my own tenant Vite (task bi9h5vrdu) is on :5174.
- **Access in enforcement:** the tenant checks the JWT, but no per-app role. Any signed-in hub user may read, `NoAccess.svelte` exists but nothing uses it, and the data is public regulator data. So the `access` spec proves what enforcement actually does: signed out gets the public pages and no `/api` call; signed in as a user of any role gets the data; an `/api` read without a token is 401. Whether enforcement should require an app role is a product question for you. I park it and don't decide it here.

## Approach

1. **The pin and the copies:**
   - `npm install -E -D @playwright/test@1.65.2` (in `frontend/`);
   - then `~/Desktop/sertantai-hub/devkit/sync.sh enforcement --apply` from a clean tree, which writes this repo's three `e2e/sertantai/` files; I review the diff;
   - `frontend/playwright.config.ts`: `sertantaiConfig({ port: 5174 })`;
   - `tsconfig.json`: add `"e2e"` to `include`;
   - check that eslint and prettier cover `e2e/`.
2. **`frontend/e2e/helpers.ts`:** only app-specific helpers, such as `API` (`PUBLIC_API_URL` or `http://localhost:4022`), `gotoIdle(page, path)` (the networkidle wait), and an `/api` call recorder. The users come from `testUsers('enforcement-e2e-')`.
3. **The specs:**
   - **`hub-signin.spec.ts`:** a seeded member signs in, goes through `/auth/callback`, and lands on `/cases` with rows (the grid loads from `/api/grid/cases/rows`). Then the access cookie is cleared, and the next data load gives exactly one refresh (200) and a loaded page.
   - **`access.spec.ts`:**
     - signed out, `/`, `/about` and `/privacy` load and make no `/api` call;
     - signed out, a data page (`/cases`) shows the sign-in prompt or redirect it shows today, which I'll read in the code;
     - a direct `GET /api/tables/cases` with no token is 401;
     - each hub role (owner, admin, member, viewer) reads `/cases`.
   - **The refresh-fail case**, inside `hub-signin`: both cookies cleared, then the local data is cleared and the browser goes to the hub's `/login` (only the URL is asserted, so the hub needn't serve it).
   - **`screens.spec.ts`:** `checkPage` over `VIEWPORTS` × `THEMES`, for every tenant route with no parameter, signed in. The routes are read from `src/routes`, without `test-markdown` (a dev page) and `auth/callback`.
   - **The reset:** `afterAll` asserts that `users.reset()` returns `[]`, in each spec file.
4. **`frontend/e2e/README.md`:** the run recipe (the servers and ports, the env, the auth :4010 rule, `npm run test:e2e`). Add a `test:e2e` script (`playwright test`).
5. **The run** (your go, with the servers; see "Runs that write"):
   - auth from source on :4010, after messaging the auth session;
   - the tenant backend on :4022 against the dev DB, read only;
   - Vite on :5174 with `PUBLIC_API_URL=http://localhost:4022`. I restart my own bi9h5vrdu with that env.
6. **Docs:** CLAUDE.md gets one line (e2e: the standard, the recipe's place, local only), and the CHANGELOG none (tests only). The hub's #53 proof goes in the issue comment.

## Scope

- **In:**
  - `frontend/package.json` and its lock;
  - `frontend/playwright.config.ts`;
  - `frontend/e2e/` (the copies, helpers, three specs, README);
  - `frontend/tsconfig.json`, and the eslint or prettier config if needed;
  - CLAUDE.md.
- **Out:**
  - app code (unless a spec shows a real bug, which then becomes a Finding and is asked about);
  - per-app roles in enforcement (parked);
  - e2e in CI;
  - the admin SPA (its auth is oauth2-proxy);
  - the hub's UI sign-in.
- **Image role:** tenant (the specs drive the tenant build). No image change, since Playwright is a dev dependency.
- **Cross-service:**
  - auth on :4010: coordinate with the auth session, which shares the port;
  - the hub: the #53 proof.

## Pass rule

1. `~/Desktop/sertantai-hub/devkit/drift.sh --repo enforcement`: E2E PASS.
2. `npm run check`, `npm run lint` (0 errors) and `npm run format:check` pass with `e2e/` included. The other frontend checks pass too: `check:admin`, `test:run`, `build` and `build:admin`.
3. `npx playwright test` passes on Playwright's Firefox, with no `PW_EXECUTABLE_PATH`, against auth on :4010: all three specs.
4. After the run, `reset()` returns `[]` for `enforcement-e2e-`.
5. The `e2e/sertantai/` copies are byte-identical to the hub's masters.

**The stop:**
- auth on :4010 can't be had, or the auth session objects;
- a spec fails because of an app bug and not the test (I report it and ask);
- the refresh flow needs auth behaviour that :4010 lacks;
- the time box reaches its halfway point.

## Todos

- Build: Playwright pin 1.65.2, `sync.sh` copies, `playwright.config.ts`, tsconfig/eslint for `e2e/`
- Build: `e2e/helpers.ts`; `hub-signin.spec.ts` (sign-in, one refresh, refresh failure)
- Build: `access.spec.ts` (signed out, no token 401, each role) and `screens.spec.ts`
- Build: `e2e/README.md` (the run recipe), `test:e2e` script, CLAUDE.md line
- Verify: drift E2E PASS; the frontend checks
- Verify: the run against auth :4010 (Jason's go; auth session told), users reset
- Close: `/sertantai:session-close`; on Jason's go, push and the #53 comment and close

## Agents

`sertantai:summariser` for the Playwright and check output, if it's long.

## Runs that write

- Commits by path.
- **Your go:**
  - the message to the auth session and the start of auth on :4010 (or using it if auth's session has it up);
  - starting the tenant backend on :4022, and restarting my Vite on :5174 with the new env;
  - the push;
  - the #53 comment and close.
- `npm install` writes only `frontend/`. `browsers.sh` is needed only if a build goes missing, since all are installed.
- No dev DB writes: the tenant backend reads `public`. The test users are in auth's database, made and reset by prefix.

## Time box

2.5 hours.

## Verification

- `drift.sh --repo enforcement` (E2E);
- `diff` of each copy against `devkit/e2e/`;
- the frontend checks;
- `npx playwright test` with the servers up;
- `reset()` returning `[]`.
