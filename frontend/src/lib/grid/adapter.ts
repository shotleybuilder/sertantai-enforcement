/**
 * A GridLite adapter for one of enforcement's grids, served at
 * `GET /api/grid/:grid/:kind` (backend `Grid.Registry`)
 * over the kit's HTTP protocol (svelte-gridlite-kit#70). The server filters,
 * sorts, groups and pages, so no table is loaded whole. Requests go through
 * `authFetch`: the session cookie is sent, and a 401 refreshes once. The same
 * `storage` holds the grid's column state and its saved views. After
 * sertantai-compliance's `$lib/grid/adapter.ts`.
 */

import { createHttpAdapter } from '@shotleybuilder/gridlite-adapter-http';
import type { ViewStorage } from '@shotleybuilder/svelte-gridlite-views';
import { apiUrl, authFetch } from '$lib/auth/client';

export type GridName = 'cases' | 'notices' | 'offenders' | 'offences' | 'legislation';

export function gridAdapter(grid: GridName, storage: ViewStorage) {
	return createHttpAdapter({
		baseUrl: apiUrl(`/api/grid/${grid}`),
		storage,
		fetch: (input, init) => authFetch(input, init)
	});
}

export type GridAdapter = ReturnType<typeof gridAdapter>;
