/**
 * Where Electric shapes come from (split step 7, #15; D1).
 *
 * The browser never calls Electric itself: shapes go through enforcement's
 * authenticated proxy, `GET /api/electric/v1/shape`, which checks the session,
 * allows only the published tables, and adds the Electric secret. The client's
 * `fetchClient` is `authFetch`, so requests carry the session cookie and a 401
 * refreshes the session through the hub.
 */

import { apiUrl, authFetch } from '$lib/auth/client';

export const SHAPE_URL = apiUrl('/api/electric/v1/shape');

/** `fetch`-compatible, for `ShapeStream`'s `fetchClient`. */
export const shapeFetch: typeof fetch = (input, init) => authFetch(input, init);
