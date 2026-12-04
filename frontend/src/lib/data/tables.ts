/**
 * Whole published tables (session 2026-12-04, HTTP loads): cases, offenders,
 * offences and legislation, from `GET /api/tables/:table`. Each table is small
 * enough to hold in memory, where TanStack Table filters and sorts it.
 *
 * `tableLoader` gives a table its store of rows, a load state the page shows,
 * and `load()`, which fills both. Rows come as the API sends them (Ash's JSON):
 * counts as numbers, money as strings, timestamps as ISO 8601.
 */

import { writable, type Writable } from 'svelte/store';
import { getJson } from './http';

export type LoadPhase = 'idle' | 'loading' | 'complete' | 'error';

export interface LoadState {
	phase: LoadPhase;
	total: number;
	error: string | null;
}

export const initialLoadState: LoadState = { phase: 'idle', total: 0, error: null };

export type WholeTable = 'cases' | 'offenders' | 'offences' | 'legislation';

/** All rows of `table`. */
export function loadTable<T>(table: WholeTable, opts: { fresh?: boolean } = {}): Promise<T[]> {
	return getJson<T[]>(`/api/tables/${table}`, opts);
}

export interface TableLoader<T> {
	rows: Writable<T[]>;
	state: Writable<LoadState>;
	load: (opts?: { fresh?: boolean }) => Promise<void>;
}

/** A table's rows and load state, filled by `load()` (into `rows`, if given). */
export function tableLoader<T>(
	table: WholeTable,
	rows: Writable<T[]> = writable([])
): TableLoader<T> {
	const state = writable<LoadState>({ ...initialLoadState });

	async function load(opts: { fresh?: boolean } = {}) {
		state.set({ phase: 'loading', total: 0, error: null });
		try {
			const loaded = await loadTable<T>(table, opts);
			rows.set(loaded);
			state.set({ phase: 'complete', total: loaded.length, error: null });
		} catch (error) {
			const message = error instanceof Error ? error.message : String(error);
			state.set({ phase: 'error', total: 0, error: `Couldn't load ${table}: ${message}` });
		}
	}

	return { rows, state, load };
}
