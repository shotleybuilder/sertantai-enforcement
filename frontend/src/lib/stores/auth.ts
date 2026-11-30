/**
 * The signed-in session, from `GET /api/session` (split step 7, #15). The SPA
 * never reads the JWT: the backend verifies the cookie and returns its claims.
 * Loading never redirects by itself.
 */

import { authFetch, apiUrl } from '$lib/auth/client';
import { session, type Session } from './session';

export { session, type Session };

/** Loads the session into the store; returns it, or null when signed out. */
export async function loadSession(): Promise<Session | null> {
	try {
		const res = await authFetch(apiUrl('/api/session'), {}, { onAuthFail: 'return' });
		const value = res.ok ? ((await res.json()).data as Session) : null;
		session.set(value);
		return value;
	} catch {
		session.set(null);
		return null;
	}
}
