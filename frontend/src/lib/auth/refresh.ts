/**
 * Session refresh through the hub (sertantai-auth's session contract; split
 * step 7, #15). Ported from sertantai-sif.
 *
 * The access token lives 15 minutes in the HttpOnly `sertantai_token` cookie,
 * which this code never reads. When the API answers 401, the hub's
 * `/api/auth/refresh` rotates the refresh cookie (host-only on the hub) and
 * sets a new access cookie. One refresh per tab at a time.
 */

import { PUBLIC_HUB_URL, PUBLIC_HUB_API_URL } from '$env/static/public';

/** `ok`: a new access cookie is set. `superseded`: another tab refreshed first (409), so the cookie is set too. */
export type RefreshResult = 'ok' | 'superseded' | 'failed';

let inFlight: Promise<RefreshResult> | null = null;

/** Refresh the session, single-flight: concurrent 401s share one request. */
export function refreshSession(): Promise<RefreshResult> {
	if (!inFlight) {
		inFlight = doRefresh().finally(() => {
			inFlight = null;
		});
	}
	return inFlight;
}

async function doRefresh(): Promise<RefreshResult> {
	try {
		const res = await fetch(`${PUBLIC_HUB_API_URL}/api/auth/refresh`, {
			method: 'POST',
			credentials: 'include'
		});
		if (res.ok) return 'ok';
		if (res.status === 409) return 'superseded';
		return 'failed';
	} catch {
		return 'failed';
	}
}

/** Send the browser to the hub's sign-in. */
export function redirectToLogin(): void {
	window.location.assign(`${PUBLIC_HUB_URL}/login`);
}
