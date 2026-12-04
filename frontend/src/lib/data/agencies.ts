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
