import { sertantaiConfig } from './e2e/sertantai/config';

// The fleet's e2e config (devkit/e2e/README.md): Firefox by default, PW_BROWSER=chromium
// to opt in. A run needs auth from source on :4010, the tenant backend on :4022 and
// this Vite on :5174 pointed at it (e2e/README.md). One worker: the specs share auth's
// test users under one prefix. Optional env:
//   PW_BROWSER          firefox (default) | chromium
//   PW_EXECUTABLE_PATH  a browser binary instead of Playwright's own (escape hatch only)
//   PLAYWRIGHT_BASE_URL the frontend URL (default http://localhost:5174)
//   AUTH_TEST_URL       auth's URL for the test helpers (default http://localhost:4010)
//   E2E_API_URL         the tenant backend (default http://localhost:4022)
export default sertantaiConfig({ port: 5174 });
