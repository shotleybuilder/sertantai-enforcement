// Enforcement's own e2e helpers (the shared ones are in ./sertantai/, fleet copies).
import { expect, type Page } from '@playwright/test';
import { testUsers } from './sertantai/auth';

/** The tenant backend the Vite under test reads (its PUBLIC_API_URL). */
export const API_URL = process.env.E2E_API_URL || 'http://localhost:4022';
/** The hub, where a failed refresh sends the browser. */
export const HUB_URL = process.env.HUB_URL || 'http://localhost:5173';

/** Enforcement's test users, all under one prefix (devkit/e2e/README.md). */
export const users = testUsers('enforcement-e2e-');

/**
 * Open a page and let the network settle. Firefox reports Vite's aborted dev-module
 * imports as page errors when a test moves on too early.
 */
export async function gotoIdle(page: Page, path: string): Promise<void> {
	await page.goto(path, { waitUntil: 'networkidle' });
}

/** Records the paths of every call to the tenant API, in order. */
export function recordApiCalls(page: Page): string[] {
	const calls: string[] = [];
	page.on('request', (req) => {
		const url = new URL(req.url());
		if (url.origin === new URL(API_URL).origin && url.pathname.startsWith('/api/')) {
			calls.push(url.pathname);
		}
	});
	return calls;
}

/**
 * Stand in for the hub's `POST /api/auth/refresh`. signIn sets only the access
 * cookie, so a real refresh would need the hub pointed at auth on :4010. This
 * tests enforcement's side: one refresh on a 401, then the retry.
 * `token` given: the refresh "works" (the access cookie comes back, 200).
 * `token` null: the refresh fails (401).
 * Returns the statuses it answered with.
 */
export async function stubRefresh(page: Page, token: string | null): Promise<number[]> {
	const answered: number[] = [];
	await page.route('**/api/auth/refresh', async (route) => {
		if (token) {
			await page.context().addCookies([
				{
					name: 'sertantai_token',
					value: token,
					domain: 'localhost',
					path: '/',
					httpOnly: true,
					sameSite: 'Strict'
				}
			]);
			answered.push(200);
			await route.fulfill({ status: 200, json: { ok: true } });
		} else {
			answered.push(401);
			await route.fulfill({ status: 401, json: { error: 'unauthorized' } });
		}
	});
	return answered;
}

/** The cases grid has at least one row of data. */
export async function expectCaseRows(page: Page): Promise<void> {
	await expect(page.locator('table tbody tr').first()).toBeVisible({ timeout: 30_000 });
}
