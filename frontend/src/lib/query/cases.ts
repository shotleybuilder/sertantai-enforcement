/**
 * TanStack Query functions for Cases
 *
 * Queries that read from TanStack DB and provide reactive data to components
 */

import { createQuery } from '@tanstack/svelte-query';
import { casesStore } from '$lib/stores/cases';
import { get } from 'svelte/store';
import type { Case } from '$lib/db/schema';
import { cases as casesLoader } from '$lib/data/loaders';

/**
 * Query key factory for cases
 */
export const casesKeys = {
	all: ['cases'] as const,
	lists: () => [...casesKeys.all, 'list'] as const,
	list: (filters?: any) => [...casesKeys.lists(), filters] as const,
	details: () => [...casesKeys.all, 'detail'] as const,
	detail: (id: string) => [...casesKeys.details(), id] as const
};

/**
 * All cases, from `casesStore`. A page opened directly (#49) finds the store
 * empty, so this loads it first (`$lib/data/loaders`). `getJson` shares an
 * in-flight request, so a page that also calls `cases.load()` makes one request.
 */
export async function fetchAllCases(): Promise<Case[]> {
	if (get(casesLoader.state).phase !== 'complete') {
		await casesLoader.load();
		const { phase, error } = get(casesLoader.state);
		if (phase === 'error') throw new Error(error ?? "Couldn't load cases");
	}
	return get(casesStore);
}

/**
 * Query hook for all cases
 *
 * Usage in Svelte components:
 * ```svelte
 * <script>
 *   import { useCasesQuery } from '$lib/query/cases'
 *   const casesQuery = useCasesQuery()
 * </script>
 *
 * {#if $casesQuery.isLoading}
 *   Loading...
 * {:else if $casesQuery.isError}
 *   Error: {$casesQuery.error}
 * {:else}
 *   {#each $casesQuery.data as case_}
 *     ...
 *   {/each}
 * {/if}
 * ```
 */
export function useCasesQuery() {
	return createQuery({
		queryKey: casesKeys.list(),
		queryFn: fetchAllCases,
		// The cases page invalidates this query once the load completes
		refetchOnMount: false,
		refetchOnReconnect: false,
		refetchOnWindowFocus: false
	});
}

/**
 * Fetch a single case by ID
 */
async function fetchCaseById(id: string): Promise<Case | undefined> {
	const cases = get(casesStore);
	return cases.find((c) => c.id === id);
}

/**
 * Query hook for a single case
 */
export function useCaseQuery(id: string) {
	return createQuery({
		queryKey: casesKeys.detail(id),
		queryFn: () => fetchCaseById(id),
		enabled: !!id // Only run if ID is provided
	});
}
