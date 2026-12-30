import { test } from '@playwright/test';
import { signIn } from './sertantai/auth';
import { THEMES, VIEWPORTS, checkPage, setTheme } from './sertantai/screens';
import { users } from './helpers';

// Every tenant route with no parameter, at phone and desktop width, light and dark:
// no sideways scroll (devkit/e2e/README.md). SCREENS_DIR=<dir outside the repo>
// keeps the screenshots. /auth/callback redirects, and /test-markdown is a dev page.
const ROUTES = [
	'/',
	'/about',
	'/agencies',
	'/cases',
	'/contact',
	'/dashboard',
	'/data',
	'/help',
	'/help/cases',
	'/help/getting-started',
	'/help/notices',
	'/help/offenders',
	'/help/reference',
	'/help/reports',
	'/help/tables',
	'/legislation',
	'/notices',
	'/offences',
	'/offenders',
	'/privacy',
	'/reports',
	'/reports/agencies',
	'/reports/offenders',
	'/support',
	'/terms'
];

test.afterAll(async () => {
	await users.reset();
});

for (const viewport of VIEWPORTS) {
	for (const theme of THEMES) {
		test(`screens at ${viewport.name}, ${theme}`, async ({ page }) => {
			test.setTimeout(5 * 60_000);
			await page.setViewportSize({ width: viewport.width, height: viewport.height });
			await setTheme(page, theme);
			const user = await users.seedUser({ role: 'member' });
			await signIn(page, user, '/');

			for (const path of ROUTES) {
				await checkPage(page, path, `${viewport.name}-${theme}`);
			}
		});
	}
}
