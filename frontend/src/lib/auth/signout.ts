/**
 * Sign-out (auth's session contract C15; as sertantai-calibration's).
 *
 * The session's cookies belong to auth and the hub, so enforcement can't drop
 * them itself: the hub's `/api/auth/logout` revokes the refresh token and
 * clears them, cross-origin with credentials (the hub allows the apps'
 * origins, `SERVICE_ORIGINS`). Then enforcement clears what it holds
 * (`endSession`: the claims and the data kept in localStorage) and goes to the
 * hub. It goes even if the logout call fails, so a click never leaves the user
 * looking signed in here.
 */

import { PUBLIC_HUB_API_URL, PUBLIC_HUB_URL } from '$app/env/public';
import { endSession } from './client';

export async function signOut(): Promise<void> {
	try {
		await fetch(`${PUBLIC_HUB_API_URL}/api/auth/logout`, {
			method: 'POST',
			credentials: 'include'
		});
	} catch {
		// The hub is unreachable: still clear and leave.
	}
	endSession();
	window.location.assign(PUBLIC_HUB_URL);
}
