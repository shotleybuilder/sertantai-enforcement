/**
 * The admin SPA's HTTP helpers.
 *
 * `API` is the admin API's base: `PUBLIC_API_URL` is empty in the admin image
 * (same origin) and `http://localhost:4002` in dev. Never hard-code a host
 * (8d finding: most admin modules called localhost:4002, so only the
 * releases page worked in prod).
 *
 * `adminFetch` is `fetch`, except that a 401 (oauth2-proxy's answer when its
 * 12h session cookie has expired) sends the browser to sign in again and back
 * to the current page (8d Finding 3).
 */
import { PUBLIC_API_URL } from '$env/static/public';

export const API = `${PUBLIC_API_URL}/api`;

/** The sign-in URL that returns to `path` afterwards. */
export function signInUrl(path: string): string {
	return `/oauth2/start?rd=${encodeURIComponent(path)}`;
}

export async function adminFetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response> {
	const response = await fetch(input, init);
	if (response.status === 401 && typeof window !== 'undefined') {
		window.location.assign(signInUrl(window.location.pathname + window.location.search));
	}
	return response;
}
