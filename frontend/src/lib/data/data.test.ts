/**
 * The HTTP data layer (session 2026-12-04, HTTP loads; pass rule 4):
 * `getJson`'s sharing, memory, `fresh` and retry; the whole-table loader;
 * notices' paths and the cap; the agencies refetch after an admin write.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { get, writable } from 'svelte/store';
import { getJson, clearKept, HttpError } from './http';
import { tableLoader } from './tables';
import { notices, noticesState, noticesPath, searchNotices } from './notices';
import { loadAgencies } from './agencies';
import { agenciesStore } from '$lib/stores/agencies';
import type { Case, Offender } from '$lib/db/schema';

const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 });

let fetchMock: ReturnType<typeof vi.fn>;

beforeEach(() => {
	clearKept();
	fetchMock = vi.fn();
	vi.stubGlobal('fetch', fetchMock);
});

afterEach(() => {
	vi.unstubAllGlobals();
});

describe('getJson', () => {
	it('shares a request in flight, and keeps the answer', async () => {
		fetchMock.mockResolvedValue(ok([1]));

		const [a, b] = await Promise.all([getJson('/api/x'), getJson('/api/x')]);
		expect(a).toEqual([1]);
		expect(b).toEqual([1]);
		expect(await getJson('/api/x')).toEqual([1]);
		expect(fetchMock).toHaveBeenCalledTimes(1);
	});

	it('fresh skips the kept answer', async () => {
		fetchMock.mockResolvedValueOnce(ok([1])).mockResolvedValueOnce(ok([2]));

		await getJson('/api/x');
		expect(await getJson('/api/x', { fresh: true })).toEqual([2]);
		expect(fetchMock).toHaveBeenCalledTimes(2);
	});

	it('keeps only the last 10 answers', async () => {
		fetchMock.mockImplementation(() => Promise.resolve(ok([])));

		for (let i = 0; i < 11; i++) await getJson(`/api/x${i}`);
		await getJson('/api/x10');
		expect(fetchMock).toHaveBeenCalledTimes(11);
		await getJson('/api/x0');
		expect(fetchMock).toHaveBeenCalledTimes(12);
	});

	it('a truncated body is retried once, bypassing the HTTP cache', async () => {
		fetchMock
			.mockResolvedValueOnce(new Response('[{"a":1},', { status: 200 }))
			.mockResolvedValueOnce(ok([{ a: 1 }]));

		expect(await getJson('/api/x')).toEqual([{ a: 1 }]);
		expect(fetchMock.mock.calls[1][1].cache).toBe('reload');
	});

	it('a second failure is an error, and an HTTP error is not retried', async () => {
		fetchMock
			.mockRejectedValueOnce(new TypeError('network'))
			.mockRejectedValueOnce(new TypeError('network'));
		await expect(getJson('/api/x')).rejects.toThrow('network');

		fetchMock.mockResolvedValueOnce(new Response('{}', { status: 500 }));
		await expect(getJson('/api/y')).rejects.toBeInstanceOf(HttpError);
		expect(fetchMock).toHaveBeenCalledTimes(3);
	});
});

describe('tableLoader', () => {
	it("fills its store with the API's rows, typed as the schema says", async () => {
		const row = {
			id: 'c1',
			offence_fine: '17000',
			is_ea_multi_violation: false,
			ea_total_violation_count: 3,
			inserted_at: '2026-11-30T19:08:26.011324Z'
		};
		fetchMock.mockResolvedValueOnce(ok([row]));

		const store = writable<Case[]>([]);
		const loader = tableLoader<Case>('cases', store);
		await loader.load();

		const [loaded] = get(store);
		expect(fetchMock.mock.calls[0][0]).toBe('http://localhost:4002/api/tables/cases');
		expect(typeof loaded.offence_fine).toBe('string');
		expect(typeof loaded.ea_total_violation_count).toBe('number');
		expect(typeof loaded.is_ea_multi_violation).toBe('boolean');
		expect(get(loader.state)).toEqual({ phase: 'complete', total: 1, error: null });
	});

	it('an offender row keeps its arrays and counts', async () => {
		fetchMock.mockResolvedValueOnce(ok([{ id: 'o1', agencies: ['HSE'], total_cases: 2 }]));
		const loader = tableLoader<Offender>('offenders');
		await loader.load();
		const [loaded] = get(loader.rows);
		expect(Array.isArray(loaded.agencies)).toBe(true);
		expect(typeof loaded.total_cases).toBe('number');
	});

	it('a failure is an error state', async () => {
		fetchMock.mockResolvedValueOnce(new Response('{}', { status: 500 }));
		const loader = tableLoader<Case>('cases');
		await loader.load();
		expect(get(loader.state).phase).toBe('error');
	});
});

describe('notices', () => {
	it('no filter is the default window; filters become params', () => {
		expect(noticesPath()).toBe('/api/notices');
		expect(noticesPath({ searchTerm: '  ' })).toBe('/api/notices');
		expect(noticesPath({ searchTerm: ' asbestos ', dateFrom: '2020-01-01', agencyId: 'a1' })).toBe(
			'/api/notices?from=2020-01-01&agency=a1&q=asbestos'
		);
	});

	it('the default window, then a capped search that keeps the rows', async () => {
		fetchMock
			.mockResolvedValueOnce(ok({ count: 1, capped: false, rows: [{ id: 'n1' }] }))
			.mockResolvedValueOnce(ok({ count: 9000, capped: true, rows: [] }));

		await searchNotices();
		expect(get(notices)).toEqual([{ id: 'n1' }]);
		expect(get(noticesState)).toMatchObject({ defaultWindow: true, count: 1, cappedCount: null });

		await searchNotices({ dateFrom: '2000-01-01' });
		expect(get(notices)).toEqual([{ id: 'n1' }]);
		expect(get(noticesState)).toMatchObject({ defaultWindow: true, cappedCount: 9000 });
	});

	it('a search under the cap replaces the rows', async () => {
		fetchMock.mockResolvedValueOnce(
			ok({ count: 2, capped: false, rows: [{ id: 'a' }, { id: 'b' }] })
		);

		await searchNotices({ searchTerm: 'scaffold' });
		expect(get(notices)).toHaveLength(2);
		expect(get(noticesState)).toMatchObject({ defaultWindow: false, count: 2, cappedCount: null });
		expect(fetchMock.mock.calls[0][0]).toBe('http://localhost:4002/api/notices?q=scaffold');
	});
});

describe('agencies', () => {
	it('a fresh load (what an admin write triggers) refetches and updates the store', async () => {
		fetchMock
			.mockResolvedValueOnce(ok({ success: true, data: [{ id: 'a1', code: 'hse' }] }))
			.mockResolvedValueOnce(ok({ success: true, data: [] }));

		await loadAgencies({ fresh: true });
		expect(get(agenciesStore)).toHaveLength(1);

		// After a delete, the invalidated query loads again.
		await loadAgencies({ fresh: true });
		expect(fetchMock).toHaveBeenCalledTimes(2);
		expect(fetchMock.mock.calls[1][0]).toBe('http://localhost:4002/api/agencies');
		expect(get(agenciesStore)).toEqual([]);
	});
});
