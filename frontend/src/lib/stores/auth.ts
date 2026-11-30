/**
 * The signed-in session, from `GET /api/session` (split step 7, #15). The SPA
 * never reads the JWT: the backend verifies the cookie and returns its claims.
 * `null` means signed out (or not loaded yet); it never redirects by itself.
 */

import { writable } from 'svelte/store';
import { authFetch, apiUrl } from '$lib/auth/client';

export interface Session {
	sub: string;
	org_id: string;
	role: 'owner' | 'admin' | 'member' | 'viewer';
	name: string | null;
	email: string | null;
	org_name: string | null;
}

export const session = writable<Session | null>(null);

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
