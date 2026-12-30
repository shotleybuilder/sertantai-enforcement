// Master: sertantai-hub devkit/e2e/auth.ts (copied to frontend/e2e/sertantai/).
// Test users from sertantai-auth's /dev/test routes, and the hub's sign-in
// (devkit/e2e/README.md, "Test users"). Auth runs from source on :4010 (the dev
// container has no /dev/test routes); tell auth's session before using it.
// Each repo seeds and resets under its own prefix only, never the bare
// @test.sertantai.com: other repos keep their test users there too.
import type { Page } from '@playwright/test';

export const AUTH_URL = process.env.AUTH_TEST_URL || 'http://localhost:4010';
export const HUB_URL = process.env.HUB_URL || 'http://localhost:5173';
export const TEST_DOMAIN = 'test.sertantai.com';

export type Role = 'owner' | 'admin' | 'member' | 'viewer';

export interface User {
	user_id: string;
	email: string;
	org_id: string;
	role: string;
	token: string;
	password: string;
}

export interface SeedOptions {
	role: Role;
	/** The user's display name. */
	name?: string;
	/** Join this existing org instead of creating one. */
	org_id?: string;
	/** A new org's name; give it the prefix (`orgName`) so the reset finds it. */
	org_name?: string;
	/** Per-app roles, e.g. { sif: 'member' }; auth enables each app on the org. */
	apps?: Record<string, Role>;
	/** A fixed address; by default a unique one under the prefix. */
	email?: string;
}

const PREFIX_RE = /^[a-z][a-z0-9-]*[a-z0-9][-+]$/;

/**
 * The test users of one repo, all under `prefix` (`<app>-e2e-`, or one of the
 * hub's `confirm+`…). It refuses a prefix that could match another repo's users.
 */
export function testUsers(prefix: string) {
	if (!PREFIX_RE.test(prefix)) {
		throw new Error(
			`testUsers: "${prefix}" is not a test-user prefix (lower case, at least 3 characters, ending in - or +)`
		);
	}
	const json = { 'Content-Type': 'application/json' };

	const uniqueEmail = (label = 'user'): string =>
		`${prefix}${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@${TEST_DOMAIN}`;

	const orgName = (label: string): string => `${prefix}${label}-${Date.now()}`;

	/** A confirmed user, without TOTP. */
	async function seedUser({ email, ...opts }: SeedOptions): Promise<User> {
		const res = await fetch(`${AUTH_URL}/dev/test/seed`, {
			method: 'POST',
			headers: json,
			body: JSON.stringify({ email: email ?? uniqueEmail(opts.role), totp: false, ...opts })
		});
		if (!res.ok) throw new Error(`seed failed (${res.status}): ${await res.text()}`);
		const user = (await res.json()) as User;
		if (opts.org_id && user.org_id !== opts.org_id) throw new Error('seed ignored org_id');
		return user;
	}

	/** Deletes this prefix's users (auth removes their emptied orgs) and returns the prefix's orgs left: none if it worked. */
	async function reset(): Promise<unknown[]> {
		const res = await fetch(`${AUTH_URL}/dev/test/reset`, {
			method: 'POST',
			headers: json,
			body: JSON.stringify({ delete_users_matching: prefix })
		});
		if (!res.ok) throw new Error(`reset failed (${res.status}): ${await res.text()}`);
		const left = await fetch(`${AUTH_URL}/dev/test/orgs?matching=${encodeURIComponent(prefix)}`, {
			headers: json
		});
		return left.ok ? ((await left.json()) as { orgs: unknown[] }).orgs : [];
	}

	return { prefix, uniqueEmail, orgName, seedUser, reset };
}

/**
 * Signs in as the hub's tile does: the HttpOnly `sertantai_token` cookie, then
 * the app's /auth/callback. Cookies ignore the port, so one cookie on localhost
 * reaches the SPA and its API.
 */
export async function signIn(page: Page, user: Pick<User, 'token'>, dest = '/'): Promise<void> {
	await page.context().addCookies([
		{
			name: 'sertantai_token',
			value: user.token,
			domain: 'localhost',
			path: '/',
			httpOnly: true,
			sameSite: 'Strict'
		}
	]);
	await page.goto(`/auth/callback?dest=${encodeURIComponent(dest)}`);
	await page.waitForURL((url) => url.pathname === dest);
}

/**
 * Headers for a direct API call as `user`. An unsafe call (POST, PUT, PATCH,
 * DELETE) made with the cookie needs an allowed Origin, so pass the app's.
 */
export function apiHeaders(
	user: Pick<User, 'token'>,
	opts: { origin?: string; json?: boolean } = {}
): Record<string, string> {
	return {
		Authorization: `Bearer ${user.token}`,
		...(opts.origin ? { Origin: opts.origin } : {}),
		...(opts.json ? { 'Content-Type': 'application/json' } : {})
	};
}
