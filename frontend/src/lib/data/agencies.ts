/**
 * Agencies, from `GET /api/agencies` (session 2026-12-04, HTTP loads, D6).
 * A handful of rows, loaded whole into `agenciesStore`. The admin writes
 * invalidate the agencies queries, which reload them `fresh`.
 */

import { writable } from 'svelte/store';
import { agenciesStore } from '$lib/stores/agencies';
import type { Agency } from '$lib/db/schema';
import { getJson } from './http';
import { initialLoadState, type LoadState } from './tables';

export const agenciesState = writable<LoadState>({ ...initialLoadState });

/** Load every agency into `agenciesStore`, and return them. */
export async function loadAgencies({ fresh = false }: { fresh?: boolean } = {}): Promise<Agency[]> {
	agenciesState.set({ phase: 'loading', total: 0, error: null });
	try {
		const { data } = await getJson<{ data: Agency[] }>('/api/agencies', { fresh });
		agenciesStore.set(data);
		agenciesState.set({ phase: 'complete', total: data.length, error: null });
		return data;
	} catch (error) {
		const message = error instanceof Error ? error.message : String(error);
		agenciesState.set({ phase: 'error', total: 0, error: `Couldn't load agencies: ${message}` });
		throw error;
	}
}

/**
 * The agency a list page starts filtered to: `?agency=<code>` in its URL (the
 * dashboard and `/agencies` link with the code). Returns the agency's id, or
 * null when there is no parameter, the code is unknown, or the agencies can't
 * be loaded (the list then opens unfiltered).
 */
export async function agencyIdFromUrl(url: {
	searchParams: { get(name: string): string | null };
}): Promise<string | null> {
	const code = url.searchParams.get('agency')?.trim().toLowerCase();
	if (!code) return null;
	try {
		const agencies = await loadAgencies();
		return agencies.find((a) => String(a.code).toLowerCase() === code)?.id ?? null;
	} catch {
		return null;
	}
}
