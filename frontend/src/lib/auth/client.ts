/**
 * Fetch client for enforcement's API (sertantai-auth's session contract; split
 * step 7, #15). Ported from sertantai-sif.
 *
 * No JWT in JS: requests carry the HttpOnly `sertantai_token` cookie, which the
 * backend verifies. On a 401 the session is refreshed through the hub and the
 * request retried once. If that fails, the browser goes to the hub's sign-in,
 * unless the caller asks for the 401 back (`onAuthFail: 'return'`).
 *
 * `authFetch` has `fetch`'s signature, so it is also the Electric shapes'
 * `fetchClient`.
 */

import { PUBLIC_API_URL } from '$env/static/public';
import { refreshSession, redirectToLogin } from './refresh';

export interface AuthFetchOptions {
	/** What to do when the session can't be refreshed. Default: redirect to the hub's sign-in. */
	onAuthFail?: 'redirect' | 'return';
}

/** Resolves a path (`/api/…`) against the API's origin. */
export const apiUrl = (path: string) => `${PUBLIC_API_URL}${path}`;

/** Fetch with the session cookie: refresh and retry once on a 401. */
export async function authFetch(
	input: Parameters<typeof fetch>[0],
	init: Parameters<typeof fetch>[1] = {},
	{ onAuthFail = 'redirect' }: AuthFetchOptions = {}
): Promise<Response> {
	const send = () => fetch(input, { ...init, credentials: 'include' });

	const res = await send();
	if (res.status !== 401) return res;

	const refreshed = await refreshSession();
	if (refreshed !== 'failed') {
		const retry = await send();
		if (retry.status !== 401) return retry;
	}

	if (onAuthFail === 'redirect') redirectToLogin();
	return res;
}
