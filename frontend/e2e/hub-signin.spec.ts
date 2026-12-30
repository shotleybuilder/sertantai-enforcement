import { expect, test } from '@playwright/test';
import { signIn } from './sertantai/auth';
import { HUB_URL, expectCaseRows, recordApiCalls, stubRefresh, users } from './helpers';

// The hub's sign-in as its Enforcement tile does it (the sertantai_token cookie,
// then /auth/callback), and the session refresh when the access cookie has gone
// (split step 7, #15; the fleet e2e standard, #53).

test.afterAll(async () => {
	expect(await users.reset()).toEqual([]);
});

test('a hub user lands on the cases through /auth/callback, with rows', async ({ page }) => {
	const user = await users.seedUser({ role: 'member' });
	const calls = recordApiCalls(page);

	await signIn(page, user, '/cases');

	await expectCaseRows(page);
	expect(calls).toContain('/api/session');
	expect(calls.some((p) => p.startsWith('/api/grid/cases'))).toBe(true);
});

test('an expired access cookie is refreshed once, and the page loads', async ({ page }) => {
	const user = await users.seedUser({ role: 'member' });
	await signIn(page, user, '/cases');
	await expectCaseRows(page);
	// Let the first load finish, so only the reload meets the expired cookie.
	await page.waitForLoadState('networkidle');

	// The access cookie goes, as it does after 15 minutes.
	await page.context().clearCookies({ name: 'sertantai_token' });
	const refreshes = await stubRefresh(page, user.token);

	await page.reload({ waitUntil: 'networkidle' });

	await expectCaseRows(page);
	expect(refreshes).toEqual([200]);
	expect((await page.context().cookies()).map((c) => c.name)).toContain('sertantai_token');
});

test('a refresh that fails clears the local data and goes to the hub sign-in', async ({ page }) => {
	const user = await users.seedUser({ role: 'member' });
	await signIn(page, user, '/cases');
	await expectCaseRows(page);
	await page.evaluate(() => localStorage.setItem('ehs-enforcement-e2e-marker', '1'));

	await page.context().clearCookies({ name: 'sertantai_token' });
	const refreshes = await stubRefresh(page, null);
	// Don't load the hub itself: only where the browser is sent matters.
	await page.route(`${HUB_URL}/**`, (route) => route.fulfill({ status: 200, body: 'hub' }));

	await page.reload();
	await page.waitForURL(`${HUB_URL}/login`);

	expect(refreshes[0]).toBe(401);
	await page.goto('/about');
	expect(await page.evaluate(() => localStorage.getItem('ehs-enforcement-e2e-marker'))).toBeNull();
});
