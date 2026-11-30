import { describe, it, expect, beforeAll, afterEach, afterAll, vi } from 'vitest';
import { http, HttpResponse } from 'msw';
import { setupServer } from 'msw/node';
import {
	fetchReleases,
	fetchRelease,
	fetchHolds,
	draftRelease,
	releaseAction,
	clearHold,
	availableActions,
	changedFields,
	isInFlight,
	type Release,
	type SampleEntry
} from './releases';

vi.mock('$env/static/public', () => ({
	PUBLIC_API_URL: 'http://localhost:4002'
}));

const API = 'http://localhost:4002/api/admin';

const release = (overrides: Partial<Release> = {}): Release => ({
	id: 'r1',
	status: 'draft',
	watermark: null,
	items_hash: null,
	counts: null,
	check_results: null,
	check_set_version: null,
	sample_seed: 7,
	drafted_by_login: 'dev-admin',
	approved_by_login: null,
	approved_at: null,
	rejected_by_login: null,
	rejected_at: null,
	published_at: null,
	error: null,
	rolled_back_at: null,
	rolled_back_by_login: null,
	inserted_at: '2026-11-30T18:00:00Z',
	updated_at: '2026-11-30T18:00:00Z',
	...overrides
});

const server = setupServer();
beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());

describe('releases API', () => {
	it('lists releases, unwrapping the data envelope', async () => {
		server.use(
			http.get(`${API}/releases`, () => HttpResponse.json({ success: true, data: [release()] }))
		);

		expect(await fetchReleases()).toEqual([release()]);
	});

	it('fetches one release with its sample', async () => {
		const detail = { ...release(), sample: { cases: [], notices: [] } };
		server.use(
			http.get(`${API}/releases/r1`, () => HttpResponse.json({ success: true, data: detail }))
		);

		expect(await fetchRelease('r1')).toEqual(detail);
	});

	it('drafts with a POST', async () => {
		let method = '';
		server.use(
			http.post(`${API}/releases`, ({ request }) => {
				method = request.method;
				return HttpResponse.json({ success: true, data: release() }, { status: 201 });
			})
		);

		expect((await draftRelease()).status).toBe('draft');
		expect(method).toBe('POST');
	});

	it.each(['checks', 'approve', 'reject', 'rollback'] as const)(
		'posts the %s action to the release',
		async (action) => {
			let path = '';
			server.use(
				http.post(`${API}/releases/r1/:action`, ({ request }) => {
					path = request.url.replace('http://localhost:4002', '');
					return HttpResponse.json({ success: true, data: release() });
				})
			);

			await releaseAction('r1', action);
			expect(path).toBe(`/api/admin/releases/r1/${action}`);
		}
	);

	it("throws the API's error message", async () => {
		server.use(
			http.post(`${API}/releases`, () =>
				HttpResponse.json(
					{ success: false, error: 'Nothing has changed since the last release' },
					{ status: 409 }
				)
			)
		);

		await expect(draftRelease()).rejects.toThrow('Nothing has changed since the last release');
	});

	it('throws on a 403 with the forbidden body', async () => {
		server.use(
			http.get(`${API}/releases`, () =>
				HttpResponse.json({ success: false, error: 'forbidden' }, { status: 403 })
			)
		);

		await expect(fetchReleases()).rejects.toThrow('forbidden');
	});

	it('lists and clears holds', async () => {
		const hold = {
			id: 'h1',
			source_table: 'cases',
			row_id: 'c1',
			status: 'active',
			release_id: 'r1',
			released_in_id: null,
			cleared_by_login: null,
			cleared_at: null,
			inserted_at: '2026-11-30T18:00:00Z'
		};
		server.use(
			http.get(`${API}/release-holds`, () => HttpResponse.json({ success: true, data: [hold] })),
			http.post(`${API}/release-holds/h1/clear`, () =>
				HttpResponse.json({ success: true, data: { ...hold, status: 'cleared' } })
			)
		);

		expect(await fetchHolds()).toEqual([hold]);
		expect((await clearHold('h1')).status).toBe('cleared');
	});
});

describe('release helpers', () => {
	it('offers the actions the status allows', () => {
		expect(availableActions('draft')).toEqual(['checks']);
		expect(availableActions('awaiting_approval')).toEqual(['approve', 'reject']);
		expect(availableActions('published')).toEqual(['rollback']);
		expect(availableActions('rejected')).toEqual([]);
		expect(availableActions('publishing')).toEqual([]);
	});

	it('polls only while a release moves on its own', () => {
		expect(isInFlight('checking')).toBe(true);
		expect(isInFlight('approved')).toBe(true);
		expect(isInFlight('publishing')).toBe(true);
		expect(isInFlight('awaiting_approval')).toBe(false);
		expect(isInFlight(undefined)).toBe(false);
	});

	it('lists the changed fields of a sample entry, ignoring updated_at', () => {
		const entry: SampleEntry = {
			row_id: 'c1',
			op: 'upsert',
			row: { id: 'c1', offence_action_date: '2020-02-02', fine: '100', updated_at: 'b' },
			before: { id: 'c1', offence_action_date: null, fine: '100', updated_at: 'a' }
		};

		expect(changedFields(entry)).toEqual(['offence_action_date']);
		expect(changedFields({ ...entry, before: null })).toEqual([]);
	});
});
