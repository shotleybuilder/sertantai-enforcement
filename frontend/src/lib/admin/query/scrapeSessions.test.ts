import { describe, it, expect, beforeAll, afterEach, afterAll, vi } from 'vitest';
import { http, HttpResponse } from 'msw';
import { setupServer } from 'msw/node';
import { get } from 'svelte/store';

vi.mock('$app/environment', () => ({ browser: true }));

import { fetchScrapeSessions } from './scrapeSessions';
import { scrapeSessionsStore } from '$lib/admin/stores/scrapeSessions';

// `scrape_sessions` lives in `workbench`, which Electric can't read, so every
// poll must come from the admin API (#18 step 5)
const URL = 'http://localhost:4002/api/scraping/sessions';
const session = (id: string, status: string) => ({ id, session_id: id, status });

const server = setupServer();
beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());

describe('fetchScrapeSessions', () => {
	it('reads the API on every call, not a store filled by the first one', async () => {
		let status = 'running';
		server.use(
			http.get(URL, () => HttpResponse.json({ success: true, data: [session('s1', status)] }))
		);

		const first = await fetchScrapeSessions({ limit: 10 });
		expect(first.map((s) => s.status)).toEqual(['running']);

		status = 'completed';
		const second = await fetchScrapeSessions({ limit: 10 });
		expect(second.map((s) => s.status)).toEqual(['completed']);
		expect(get(scrapeSessionsStore).map((s) => s.status)).toEqual(['completed']);
	});

	it('throws on an API error, so the query keeps its last data', async () => {
		server.use(http.get(URL, () => new HttpResponse(null, { status: 503 })));

		await expect(fetchScrapeSessions()).rejects.toThrow(/503/);
	});
});
