/**
 * authFetch and the hub refresh against sertantai-auth's session contract
 * (split step 7, #15; SIF's tests, ported): the cookie, one refresh and retry
 * on a 401, 409 means another tab refreshed, and the hub's sign-in when the
 * session is gone. The data layer (`$lib/data/http`) uses the same client.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { get } from 'svelte/store';
import { authFetch, apiUrl } from './client';
import { session } from '$lib/stores/session';
import { refreshSession } from './refresh';
import { getJson, clearKept } from '$lib/data/http';

const respond = (status: number) => new Response('{}', { status });

/** A minimal Storage (Node's own localStorage shadows jsdom's here). */
function memoryStorage(): Storage {
	const items = new Map<string, string>();
	return {
		get length() {
			return items.size;
		},
		key: (i: number) => Array.from(items.keys())[i] ?? null,
		getItem: (k: string) => items.get(k) ?? null,
		setItem: (k: string, v: string) => void items.set(k, String(v)),
		removeItem: (k: string) => void items.delete(k),
		clear: () => items.clear()
	};
}

describe('authFetch', () => {
	let fetchMock: ReturnType<typeof vi.fn>;
	let assign: ReturnType<typeof vi.fn>;

	beforeEach(() => {
		fetchMock = vi.fn();
		assign = vi.fn();
		vi.stubGlobal('fetch', fetchMock);
		vi.stubGlobal('location', { ...window.location, assign });
		vi.stubGlobal('localStorage', memoryStorage());
	});

	afterEach(() => vi.unstubAllGlobals());

	const urls = () => fetchMock.mock.calls.map(([u]) => String(u));

	it('sends the cookie and no Authorization header', async () => {
		fetchMock.mockResolvedValueOnce(respond(200));
		await authFetch(apiUrl('/api/cases'));
		const [url, init] = fetchMock.mock.calls[0];
		expect(url).toBe('http://localhost:4002/api/cases');
		expect(init.credentials).toBe('include');
		expect(new Headers(init.headers).has('Authorization')).toBe(false);
	});

	it('on a 401 refreshes through the hub and retries once', async () => {
		fetchMock
			.mockResolvedValueOnce(respond(401))
			.mockResolvedValueOnce(respond(200))
			.mockResolvedValueOnce(respond(200));

		const res = await authFetch(apiUrl('/api/cases'));

		expect(res.status).toBe(200);
		expect(urls()).toEqual([
			'http://localhost:4002/api/cases',
			'http://localhost:4006/api/auth/refresh',
			'http://localhost:4002/api/cases'
		]);
		const refresh = fetchMock.mock.calls[1][1];
		expect(refresh.method).toBe('POST');
		expect(refresh.credentials).toBe('include');
		expect(assign).not.toHaveBeenCalled();
	});

	it('on a 409 (another tab refreshed) retries the request', async () => {
		fetchMock
			.mockResolvedValueOnce(respond(401))
			.mockResolvedValueOnce(respond(409))
			.mockResolvedValueOnce(respond(200));

		expect((await authFetch(apiUrl('/api/cases'))).status).toBe(200);
		expect(fetchMock).toHaveBeenCalledTimes(3);
	});

	it('goes to the hub sign-in when the refresh fails', async () => {
		fetchMock.mockResolvedValueOnce(respond(401)).mockResolvedValueOnce(respond(401));

		const res = await authFetch(apiUrl('/api/cases'));

		expect(res.status).toBe(401);
		expect(fetchMock).toHaveBeenCalledTimes(2);
		expect(assign).toHaveBeenCalledWith('http://localhost:5173/login');
	});

	it('goes to sign-in when the retry is still 401, and retries only once', async () => {
		fetchMock
			.mockResolvedValueOnce(respond(401))
			.mockResolvedValueOnce(respond(200))
			.mockResolvedValueOnce(respond(401));

		expect((await authFetch(apiUrl('/api/cases'))).status).toBe(401);
		expect(fetchMock).toHaveBeenCalledTimes(3);
		expect(assign).toHaveBeenCalledWith('http://localhost:5173/login');
	});

	it("with onAuthFail: 'return' hands back the 401 and doesn't redirect", async () => {
		fetchMock.mockResolvedValueOnce(respond(401)).mockResolvedValueOnce(respond(401));

		const res = await authFetch(apiUrl('/api/session'), {}, { onAuthFail: 'return' });

		expect(res.status).toBe(401);
		expect(assign).not.toHaveBeenCalled();
	});

	it('an ended session clears the session store and the local data first', async () => {
		session.set({
			sub: 's',
			org_id: 'o',
			role: 'member',
			name: null,
			email: null,
			org_name: null
		});
		localStorage.setItem('ehs-enforcement-cases', '{"x":1}');
		localStorage.setItem('ehs-enforcement-saved-views', '{}');
		localStorage.setItem('unrelated', 'keep');
		assign.mockImplementation(() => {
			expect(localStorage.getItem('ehs-enforcement-cases')).toBeNull();
		});
		fetchMock.mockResolvedValueOnce(respond(401)).mockResolvedValueOnce(respond(401));

		await authFetch(apiUrl('/api/cases'));

		expect(assign).toHaveBeenCalled();
		expect(get(session)).toBeNull();
		expect(localStorage.getItem('ehs-enforcement-cases')).toBeNull();
		expect(localStorage.getItem('ehs-enforcement-saved-views')).toBeNull();
		expect(localStorage.getItem('unrelated')).toBe('keep');
	});

	it('a refreshed session keeps the local data', async () => {
		localStorage.setItem('ehs-enforcement-cases', '{"x":1}');
		fetchMock
			.mockResolvedValueOnce(respond(401))
			.mockResolvedValueOnce(respond(200))
			.mockResolvedValueOnce(respond(200));

		await authFetch(apiUrl('/api/cases'));

		expect(localStorage.getItem('ehs-enforcement-cases')).toBe('{"x":1}');
	});

	it("doesn't refresh on other statuses", async () => {
		fetchMock.mockResolvedValueOnce(respond(403));
		expect((await authFetch(apiUrl('/api/cases'))).status).toBe(403);
		expect(fetchMock).toHaveBeenCalledTimes(1);
	});

	it('a network error on refresh counts as failed', async () => {
		fetchMock.mockResolvedValueOnce(respond(401)).mockRejectedValueOnce(new TypeError('offline'));

		expect((await authFetch(apiUrl('/api/cases'))).status).toBe(401);
		expect(assign).toHaveBeenCalledWith('http://localhost:5173/login');
	});

	it('concurrent refreshes share one request (single-flight)', async () => {
		let release: (r: Response) => void = () => {};
		fetchMock.mockReturnValueOnce(new Promise<Response>((r) => (release = r)));

		const a = refreshSession();
		const b = refreshSession();
		release(respond(200));

		expect(await a).toBe('ok');
		expect(await b).toBe('ok');
		expect(fetchMock).toHaveBeenCalledTimes(1);
	});

	it('a 401 that lands after another call refreshed retries without a second refresh', async () => {
		// Two page-load calls go out with the expired cookie. The first 401 refreshes;
		// the second 401 arrives after that refresh finished (e2e, 2026-12-30).
		let releaseB: (r: Response) => void = () => {};
		fetchMock
			.mockResolvedValueOnce(respond(401)) // A
			.mockReturnValueOnce(new Promise<Response>((r) => (releaseB = r))) // B, held
			.mockResolvedValueOnce(respond(200)) // the refresh
			.mockResolvedValueOnce(respond(200)) // A again
			.mockResolvedValueOnce(respond(200)); // B again

		const a = authFetch(apiUrl('/api/agencies'));
		const b = authFetch(apiUrl('/api/session'));
		expect((await a).status).toBe(200);
		releaseB(respond(401));
		expect((await b).status).toBe(200);

		expect(urls().filter((u) => u.endsWith('/api/auth/refresh'))).toHaveLength(1);
		expect(urls().filter((u) => u.endsWith('/api/session'))).toHaveLength(2);
		expect(assign).not.toHaveBeenCalled();
	});

	it('the data layer reads the API with the cookie', async () => {
		clearKept();
		fetchMock.mockResolvedValueOnce(new Response('[]', { status: 200 }));

		await getJson('/api/tables/cases');

		const [url, init] = fetchMock.mock.calls[0];
		expect(url).toBe('http://localhost:4002/api/tables/cases');
		expect(init.credentials).toBe('include');
	});
});
