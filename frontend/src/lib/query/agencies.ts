/**
 * TanStack Query functions for Agencies (reads)
 *
 * The list comes from `GET /api/agencies` (`$lib/data/agencies`); the single
 * agency reads use the loaded store.
 * The writes (create, update, delete) are admin-only, in
 * `$lib/admin/query/agencies` (split step 7).
 */

import { createQuery } from '@tanstack/svelte-query';
import { agenciesStore } from '$lib/stores/agencies';
import { loadAgencies } from '$lib/data/agencies';
import { get } from 'svelte/store';
import type { Agency } from '$lib/db/schema';

/**
 * Query key factory for agencies
 */
export const agenciesKeys = {
	all: ['agencies'] as const,
	lists: () => [...agenciesKeys.all, 'list'] as const,
	list: (filters?: any) => [...agenciesKeys.lists(), filters] as const,
	details: () => [...agenciesKeys.all, 'detail'] as const,
	detail: (id: string) => [...agenciesKeys.details(), id] as const
};

/**
 * Fetch all agencies from the API (fresh, so an admin write's invalidation
 * reloads them).
 */
function fetchAllAgencies(): Promise<Agency[]> {
	return loadAgencies({ fresh: true });
}

/**
 * Query hook for all agencies
 *
 * Usage in Svelte components:
 * ```svelte
 * <script>
 *   import { useAgenciesQuery } from '$lib/query/agencies'
 *   const agenciesQuery = useAgenciesQuery()
 * </script>
 *
 * {#if $agenciesQuery.isLoading}
 *   Loading...
 * {:else if $agenciesQuery.isError}
 *   Error: {$agenciesQuery.error}
 * {:else}
 *   {#each $agenciesQuery.data as agency}
 *     ...
 *   {/each}
 * {/if}
 * ```
 */
export function useAgenciesQuery() {
	return createQuery({
		queryKey: agenciesKeys.list(),
		queryFn: fetchAllAgencies,
		// Published data changes only at a release; the admin writes invalidate.
		refetchOnMount: false,
		refetchOnReconnect: false,
		refetchOnWindowFocus: false
	});
}

/**
 * Fetch a single agency by ID
 */
async function fetchAgencyById(id: string): Promise<Agency | undefined> {
	const agencies = get(agenciesStore);
	return agencies.find((a) => a.id === id);
}

/**
 * Query hook for a single agency
 */
export function useAgencyQuery(id: string) {
	return createQuery({
		queryKey: agenciesKeys.detail(id),
		queryFn: () => fetchAgencyById(id),
		enabled: !!id // Only run if ID is provided
	});
}

/**
 * Fetch a single agency by code (:hse, :onr, :orr, :ea)
 */
async function fetchAgencyByCode(code: string): Promise<Agency | undefined> {
	const agencies = get(agenciesStore);
	return agencies.find((a) => a.code === code);
}

/**
 * Query hook for a single agency by code
 */
export function useAgencyByCodeQuery(code: string) {
	return createQuery({
		queryKey: [...agenciesKeys.details(), 'code', code] as const,
		queryFn: () => fetchAgencyByCode(code),
		enabled: !!code
	});
}
