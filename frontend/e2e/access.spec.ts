import { expect, test } from '@playwright/test';
import { signIn } from './sertantai/auth';
import {
	API_URL,
	HUB_URL,
	expectCaseRows,
	gotoIdle,
	recordApiCalls,
	stubRefresh,
	users
} from './helpers';

// Who reaches what. Enforcement's data is public regulator data: the tenant checks
// the hub's JWT, not a per-app role, so any signed-in hub user reads it (a role
// check is a parked product question, session 2026-11-30-tenant-auth-e2e).

test.afterAll(async () => {
	expect(await users.reset()).toEqual([]);
});

for (const path of ['/', '/about', '/privacy']) {
	test(`signed out, ${path} loads and asks only for the session`, async ({ page }) => {
		const calls = recordApiCalls(page);
		await stubRefresh(page, null);

		await gotoIdle(page, path);

		await expect(page).toHaveURL(new RegExp(`${path === '/' ? '/$' : path}$`));
		expect(calls.every((p) => p === '/api/session')).toBe(true);
	});
}

test('signed out, a data page sends the browser to the hub sign-in', async ({ page }) => {
	await stubRefresh(page, null);
	await page.route(`${HUB_URL}/**`, (route) => route.fulfill({ status: 200, body: 'hub' }));

	await page.goto('/cases');

	await page.waitForURL(`${HUB_URL}/login`);
});

test('the API refuses a read with no token', async ({ request }) => {
	const res = await request.get(`${API_URL}/api/tables/cases`);
	expect(res.status()).toBe(401);
});

// The org roles, and viewer, which auth has as an app role only.
const READERS = [
	{ label: 'owner', seed: { role: 'owner' } },
	{ label: 'admin', seed: { role: 'admin' } },
	{ label: 'member', seed: { role: 'member' } },
	{ label: 'app viewer', seed: { role: 'member', apps: { enforcement: 'viewer' } } }
] as const;

for (const { label, seed } of READERS) {
	test(`a hub ${label} reads the cases`, async ({ page }) => {
		const user = await users.seedUser(seed);

		await signIn(page, user, '/cases');

		await expectCaseRows(page);
	});
}
