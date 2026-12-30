# Enforcement e2e (Playwright)

For sessions and developers running enforcement's browser tests. The standard is the hub's `devkit/e2e/README.md` (#53): one exact pin (`@playwright/test` 1.65.2), Playwright's own Firefox, and local runs only (CI type-checks the specs with `npm run check`).

## The parts

- `sertantai/`: the fleet copies (`config.ts`, `auth.ts`, `screens.ts`). Never edit them: change the hub's master, then `devkit/sync.sh enforcement --apply`.
- `helpers.ts`: enforcement's own helpers. The test users are under `enforcement-e2e-`; there's the API recorder and the refresh stand-in.
- The specs:
  - `hub-signin.spec.ts`: the tile's sign-in, one refresh, a failed refresh;
  - `access.spec.ts`: signed out, no token, each hub role;
  - `screens.spec.ts`: every route at 390 and 1280, light and dark.

## The servers

| What               | Port | How                                                                                                                                                                                                                                          |
| ------------------ | ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| auth, from source  | 4010 | in `sertantai-auth`: `PORT=4010 mix phx.server`. **Message auth's session first**: it shares the port, and the hub's suite uses the same users DB                                                                                            |
| the tenant backend | 4022 | from the repo root: `ENFORCEMENT_ROLE=tenant MIX_BUILD_PATH=_build/dev_tenant PORT=4022 SERTANTAI_AUTH_URL=http://localhost:4010 mix phx.server`. It reads the published `public` schema and writes nothing (:4002 is the stack's container) |
| the tenant Vite    | 5174 | from `frontend/`: `PUBLIC_API_URL=http://localhost:4022 npm run dev`                                                                                                                                                                         |

The hub (:5173, :4006) isn't needed:

- `signIn` sets the hub's cookie and opens `/auth/callback` itself;
- the refresh is stubbed in the browser (`stubRefresh`), because `signIn` has no refresh cookie, and a real refresh would need the hub pointed at :4010.

## Run

```bash
cd frontend
npm run test:e2e                          # all specs, Firefox
npx playwright test e2e/access.spec.ts    # one file
SCREENS_DIR=/tmp/enf-screens npm run test:e2e -- e2e/screens.spec.ts   # keep screenshots, outside the repo
```

Each spec file resets `enforcement-e2e-` users in `afterAll`, and never by the bare `@test.sertantai.com` domain. If the browser builds are missing, run `~/Desktop/sertantai-hub/devkit/e2e/browsers.sh`.
