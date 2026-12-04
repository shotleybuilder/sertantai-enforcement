/**
 * Notices, loaded progressively (session 2026-12-04, HTTP loads; Jason's
 * pattern). The table is too big to hold whole (48k rows), so:
 *
 * - the first view is the server's default window: the last 12 months;
 * - a filter that defines the set (dates, agency, type, search text) goes to
 *   `GET /api/notices`, which counts first and refuses over its cap of 5,000;
 *   a refused search keeps the rows on screen and says how many matched;
 * - refining the loaded rows (sorting, the table's own filters) stays local.
 *
 * The loaded rows are a cache of one answer, never a source to search: a
 * search is always the server's.
 */

import { writable } from 'svelte/store';
import type { Notice } from '$lib/db/schema';
import { getJson } from './http';

export const NOTICES_CAP = 5_000;

export interface NoticesSearchParams {
	searchTerm?: string;
	agencyId?: string;
	noticeType?: string;
	dateFrom?: string;
	dateTo?: string;
}

export interface NoticesAnswer {
	count: number;
	capped: boolean;
	rows: Notice[];
}

export interface NoticesState {
	phase: 'idle' | 'loading' | 'complete' | 'error';
	/** The rows on screen come from the default window (no filter). */
	defaultWindow: boolean;
	/** The matches of the rows on screen. */
	count: number;
	/** The last search matched more than the cap: its count, its rows not loaded. */
	cappedCount: number | null;
	error: string | null;
}

export const notices = writable<Notice[]>([]);

export const noticesState = writable<NoticesState>({
	phase: 'idle',
	defaultWindow: true,
	count: 0,
	cappedCount: null,
	error: null
});

/** The API path for `params`; no filter is the default window. */
export function noticesPath(params: NoticesSearchParams = {}): string {
	const query = new URLSearchParams();
	const set = (key: string, value?: string) => {
		const trimmed = value?.trim();
		if (trimmed) query.set(key, trimmed);
	};
	set('from', params.dateFrom);
	set('to', params.dateTo);
	set('agency', params.agencyId);
	set('type', params.noticeType);
	set('q', params.searchTerm);
	const text = query.toString();
	return text ? `/api/notices?${text}` : '/api/notices';
}

/** Search (or, with no filter, load the default window) and show the answer. */
export async function searchNotices(
	params: NoticesSearchParams = {}
): Promise<NoticesAnswer | null> {
	const path = noticesPath(params);
	noticesState.update((s) => ({ ...s, phase: 'loading', error: null }));

	try {
		const answer = await getJson<NoticesAnswer>(path);

		if (answer.capped) {
			noticesState.update((s) => ({ ...s, phase: 'complete', cappedCount: answer.count }));
		} else {
			notices.set(answer.rows);
			noticesState.set({
				phase: 'complete',
				defaultWindow: path === '/api/notices',
				count: answer.count,
				cappedCount: null,
				error: null
			});
		}

		return answer;
	} catch (error) {
		const message = error instanceof Error ? error.message : String(error);
		noticesState.update((s) => ({
			...s,
			phase: 'error',
			error: `Couldn't load notices: ${message}`
		}));
		return null;
	}
}
