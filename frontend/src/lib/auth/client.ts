/**
 * Fetch client for enforcement's API (sertantai-auth's session contract; split
 * step 7, #15). Ported from sertantai-sif.
 *
 * No JWT in JS: requests carry the HttpOnly `sertantai_token` cookie, which the
 * backend verifies. On a 401 the session is refreshed through the hub and the
 * request retried once. If another call refreshed it after this request went
 * out, the request is just retried, with no second refresh. If that fails, the browser goes to the hub's sign-in,
 * unless the caller asks for the 401 back (`onAuthFail: 'return'`).
 *
 * When the session can't be refreshed, `endSession` clears what the browser
 * holds for it before anything else happens (code review 2026-11-30,
 * finding 3).
 *
 * `authFetch` has `fetch`'s signature; `$lib/data/http` reads the API with it.
 */

import { PUBLIC_API_URL } from '$app/env/public';
import { refreshCount, refreshSession, redirectToLogin } from './refresh';
import { session } from '$lib/stores/session';

/** localStorage prefix of the TanStack DB collections (`$lib/db/index.client`). */
export const LOCAL_DATA_PREFIX = 'ehs-enforcement-';

/**
 * The session has ended: forget its claims and the synced data and saved views
 * kept in localStorage, so the next user of this browser can't read them.
 */
export function endSession(): void {
	session.set(null);
	try {
		const keys: string[] = [];
		for (let i = 0; i < localStorage.length; i++) {
			const key = localStorage.key(i);
			if (key?.startsWith(LOCAL_DATA_PREFIX)) keys.push(key);
		}
		keys.forEach((key) => localStorage.removeItem(key));
	} catch {
		// Storage blocked or unavailable: nothing is held there.
	}
}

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

	const sentAfter = refreshCount();
	const res = await send();
	if (res.status !== 401) return res;

	// Sent with a cookie a finished refresh has since replaced: retry it as is.
	const refreshed = refreshCount() !== sentAfter ? 'ok' : await refreshSession();
	if (refreshed !== 'failed') {
		const retry = await send();
		if (retry.status !== 401) return retry;
	}

	endSession();
	if (onAuthFail === 'redirect') redirectToLogin();
	return res;
}
