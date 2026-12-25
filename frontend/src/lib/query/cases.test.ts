/**
 * The cases query loads the cases when nothing has (#49), sharing the request
 * with a page that loads them too (the /cases page calls cases.load() itself).
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { get } from 'svelte/store';
import { fetchAllCases } from './cases';
import { cases } from '$lib/data/loaders';
import { casesStore } from '$lib/stores/cases';
import { clearKept } from '$lib/data/http';
import { initialLoadState } from '$lib/data/tables';

const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 });
let fetchMock: ReturnType<typeof vi.fn>;

beforeEach(() => {
	clearKept();
	casesStore.set([]);
	cases.state.set({ ...initialLoadState });
	fetchMock = vi.fn(() => Promise.resolve(ok([{ id: 'c1' }])));
	vi.stubGlobal('fetch', fetchMock);
});

afterEach(() => vi.unstubAllGlobals());

describe('fetchAllCases', () => {
	it('loads the cases when the store was never filled', async () => {
		expect(await fetchAllCases()).toEqual([{ id: 'c1' }]);
		expect(fetchMock).toHaveBeenCalledOnce();
	});

	it('shares one request with a page that loads them at the same time', async () => {
		await Promise.all([cases.load(), fetchAllCases()]);
		expect(fetchMock).toHaveBeenCalledOnce();
		expect(get(casesStore)).toEqual([{ id: 'c1' }]);
	});

	it('reads the store, with no request, once loaded', async () => {
		await cases.load();
		fetchMock.mockClear();
		expect(await fetchAllCases()).toEqual([{ id: 'c1' }]);
		expect(fetchMock).not.toHaveBeenCalled();
	});

	it('fails, rather than giving no cases, when the load fails', async () => {
		fetchMock.mockResolvedValue(new Response('boom', { status: 500 }));
		await expect(fetchAllCases()).rejects.toThrow(/Couldn't load cases/);
	});
});
