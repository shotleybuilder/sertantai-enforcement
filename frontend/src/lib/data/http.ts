/**
 * JSON reads from enforcement's API (session 2026-12-04, HTTP loads).
 *
 * - Each request carries the session cookie (`authFetch`).
 * - Requests in flight for the same path are shared.
 * - The last 10 answers are kept in memory, keyed by path; `fresh` skips them.
 * - Between visits the browser's HTTP cache holds them: the API tags each
 *   answer with the release it was read from (`ETag`), so a revisit costs a 304.
 * - A network error or a body that isn't valid JSON is retried once, with
 *   `cache: 'reload'`. The API aborts a response it can't finish, so a
 *   truncated body is never cached; the reload makes sure of it.
 */

import { authFetch, apiUrl } from '$lib/auth/client';

const MAX_KEPT = 10;
const kept = new Map<string, unknown>();
const inFlight = new Map<string, Promise<unknown>>();

export class HttpError extends Error {
	constructor(
		readonly status: number,
		message: string
	) {
		super(message);
	}
}

async function fetchJson<T>(path: string, init: RequestInit): Promise<T> {
	const res = await authFetch(apiUrl(path), init);
	if (!res.ok) throw new HttpError(res.status, `${path}: HTTP ${res.status}`);
	return (await res.json()) as T;
}

async function fetchWithRetry<T>(path: string): Promise<T> {
	try {
		return await fetchJson<T>(path, { method: 'GET' });
	} catch (error) {
		if (error instanceof HttpError) throw error;
		return await fetchJson<T>(path, { method: 'GET', cache: 'reload' });
	}
}

function keep(path: string, value: unknown) {
	kept.delete(path);
	kept.set(path, value);
	if (kept.size > MAX_KEPT) kept.delete(kept.keys().next().value as string);
}

/** GET `path` (`/api/…`) as JSON. */
export function getJson<T>(path: string, { fresh = false }: { fresh?: boolean } = {}): Promise<T> {
	if (!fresh && kept.has(path)) {
		const value = kept.get(path) as T;
		keep(path, value);
		return Promise.resolve(value);
	}

	const pending = inFlight.get(path);
	if (pending) return pending as Promise<T>;

	const request = fetchWithRetry<T>(path)
		.then((value) => {
			keep(path, value);
			return value;
		})
		.finally(() => inFlight.delete(path));

	inFlight.set(path, request);
	return request;
}

/** Forget every kept answer (tests, and the end of a session). */
export function clearKept(): void {
	kept.clear();
	inFlight.clear();
}
