/**
 * Agency writes (admin build only; moved out of `$lib/query/agencies` in split
 * step 7 so the tenant build carries no write code). They send to the admin
 * API and update local state optimistically. The reads stay in
 * `$lib/query/agencies`.
 */

import { createMutation } from '@tanstack/svelte-query';
import { agenciesStore, addAgency, updateAgency, removeAgency } from '$lib/stores/agencies';
import { queryClient } from '$lib/query/client';
import { agenciesKeys } from '$lib/query/agencies';
import { get } from 'svelte/store';
import type { Agency } from '$lib/db/schema';
import { API, adminFetch } from '$lib/admin/fetch';

/**
 * Mutation types
 */
export interface CreateAgencyInput {
	code: 'hse' | 'onr' | 'orr' | 'ea';
	name: string;
	base_url?: string | null;
	enabled?: boolean;
}

interface CreateAgencyResponse {
	success: boolean;
	data: Agency;
}

/**
 * Create agency mutation
 *
 * Sends POST request to API and updates local state optimistically
 */
async function createAgencyMutation(input: CreateAgencyInput): Promise<Agency> {
	const response = await adminFetch(`${API}/agencies`, {
		method: 'POST',
		headers: {
			'Content-Type': 'application/json'
		},
		body: JSON.stringify(input)
	});

	if (!response.ok) {
		const data = await response.json().catch(() => ({}));
		throw new Error(data.error || `HTTP ${response.status}: ${response.statusText}`);
	}

	const result: CreateAgencyResponse = await response.json();
	return result.data;
}

/**
 * Hook for creating agencies with optimistic updates
 *
 * Usage:
 * ```svelte
 * <script>
 *   import { useCreateAgencyMutation } from '$lib/admin/query/agencies'
 *   const createMutation = useCreateAgencyMutation()
 *
 *   function handleSubmit() {
 *     $createMutation.mutate({
 *       code: 'hse',
 *       name: 'Health and Safety Executive',
 *       base_url: 'https://www.hse.gov.uk',
 *       enabled: true
 *     })
 *   }
 * </script>
 *
 * {#if $createMutation.isPending}
 *   Creating...
 * {:else if $createMutation.isError}
 *   Error: {$createMutation.error.message}
 * {:else if $createMutation.isSuccess}
 *   Success!
 * {/if}
 * ```
 */
export function useCreateAgencyMutation() {
	return createMutation({
		mutationFn: createAgencyMutation,

		// Optimistic update: immediately add to UI before server responds
		onMutate: async (newAgency: CreateAgencyInput) => {
			// Cancel any outgoing refetches to avoid overwriting optimistic update
			await queryClient?.cancelQueries({ queryKey: agenciesKeys.all });

			// Snapshot the previous value for rollback
			const previousAgencies = get(agenciesStore);

			// Optimistically create a temporary agency with placeholder ID
			const optimisticAgency: Agency = {
				id: `temp-${Date.now()}`, // Temporary ID
				code: newAgency.code,
				name: newAgency.name,
				base_url: newAgency.base_url || null,
				enabled: newAgency.enabled ?? true,
				inserted_at: new Date().toISOString(),
				updated_at: new Date().toISOString()
			};

			// Optimistically update the store
			addAgency(optimisticAgency);

			// Return context with rollback data
			return { previousAgencies, optimisticAgency };
		},

		// On success: replace optimistic agency with real one from server
		onSuccess: (serverAgency, _variables, context) => {
			if (!context) return;

			// Remove the optimistic agency
			removeAgency(context.optimisticAgency.id);

			// Add the server's agency at once, then reload the list from the API
			addAgency(serverAgency);

			queryClient?.invalidateQueries({ queryKey: agenciesKeys.all });
		},

		// On error: rollback to previous state
		onError: (_error, _variables, context) => {
			if (!context) return;

			// Rollback optimistic update
			agenciesStore.set(context.previousAgencies);

			// Invalidate to refetch correct state
			queryClient?.invalidateQueries({ queryKey: agenciesKeys.all });
		}
	});
}

/**
 * Update agency input type
 */
export interface UpdateAgencyInput {
	id: string;
	name?: string;
	base_url?: string | null;
	enabled?: boolean;
}

interface UpdateAgencyResponse {
	success: boolean;
	data: Agency;
}

/**
 * Update agency mutation
 *
 * Sends PATCH request to API and updates local state optimistically
 */
async function updateAgencyMutation(input: UpdateAgencyInput): Promise<Agency> {
	const { id, ...updates } = input;

	const response = await adminFetch(`${API}/agencies/${id}`, {
		method: 'PATCH',
		headers: {
			'Content-Type': 'application/json'
		},
		body: JSON.stringify(updates)
	});

	if (!response.ok) {
		const data = await response.json().catch(() => ({}));
		throw new Error(data.error || `HTTP ${response.status}: ${response.statusText}`);
	}

	const result: UpdateAgencyResponse = await response.json();
	return result.data;
}

/**
 * Hook for updating agencies with optimistic updates
 *
 * Usage:
 * ```svelte
 * <script>
 *   import { useUpdateAgencyMutation } from '$lib/admin/query/agencies'
 *   const updateMutation = useUpdateAgencyMutation()
 *
 *   function handleUpdate() {
 *     $updateMutation.mutate({
 *       id: 'agency-uuid',
 *       name: 'Updated Name',
 *       enabled: false
 *     })
 *   }
 * </script>
 * ```
 */
export function useUpdateAgencyMutation() {
	return createMutation({
		mutationFn: updateAgencyMutation,

		// Optimistic update: immediately update in UI before server responds
		onMutate: async (updates: UpdateAgencyInput) => {
			// Cancel any outgoing refetches
			await queryClient?.cancelQueries({ queryKey: agenciesKeys.all });

			// Snapshot the previous value for rollback
			const previousAgencies = get(agenciesStore);

			// Optimistically update the agency
			const { id, ...fields } = updates;
			updateAgency(id, fields);

			// Return context with rollback data
			return { previousAgencies };
		},

		// On success: the invalidation reloads the list from the API
		onSuccess: (serverAgency, _variables, _context) => {
			// Update with server response immediately
			updateAgency(serverAgency.id, serverAgency);

			// Invalidate queries to refetch
			queryClient?.invalidateQueries({ queryKey: agenciesKeys.all });
		},

		// On error: rollback to previous state
		onError: (_error, _variables, context) => {
			if (!context) return;

			// Rollback optimistic update
			agenciesStore.set(context.previousAgencies);

			// Invalidate to refetch correct state
			queryClient?.invalidateQueries({ queryKey: agenciesKeys.all });
		}
	});
}

/**
 * Delete agency mutation
 *
 * Sends DELETE request to API and removes from local state optimistically
 */
async function deleteAgencyMutation(id: string): Promise<void> {
	const response = await adminFetch(`${API}/agencies/${id}`, {
		method: 'DELETE',
		headers: {
			'Content-Type': 'application/json'
		}
	});

	if (!response.ok) {
		const data = await response.json().catch(() => ({}));
		throw new Error(data.error || `HTTP ${response.status}: ${response.statusText}`);
	}

	// No data returned on successful delete
}

/**
 * Hook for deleting agencies with optimistic updates
 *
 * Usage:
 * ```svelte
 * <script>
 *   import { useDeleteAgencyMutation } from '$lib/admin/query/agencies'
 *   const deleteMutation = useDeleteAgencyMutation()
 *
 *   function handleDelete(id: string) {
 *     if (confirm('Are you sure?')) {
 *       $deleteMutation.mutate(id)
 *     }
 *   }
 * </script>
 * ```
 */
export function useDeleteAgencyMutation() {
	return createMutation({
		mutationFn: deleteAgencyMutation,

		// Optimistic update: immediately remove from UI before server responds
		onMutate: async (id: string) => {
			// Cancel any outgoing refetches
			await queryClient?.cancelQueries({ queryKey: agenciesKeys.all });

			// Snapshot the previous value for rollback
			const previousAgencies = get(agenciesStore);

			// Optimistically remove the agency
			removeAgency(id);

			// Return context with rollback data
			return { previousAgencies };
		},

		// On success: the invalidation reloads the list from the API
		onSuccess: (_data, _variables, _context) => {
			// Invalidate queries to refetch
			queryClient?.invalidateQueries({ queryKey: agenciesKeys.all });
		},

		// On error: rollback to previous state
		onError: (_error, _variables, context) => {
			if (!context) return;

			// Rollback optimistic update
			agenciesStore.set(context.previousAgencies);

			// Invalidate to refetch correct state
			queryClient?.invalidateQueries({ queryKey: agenciesKeys.all });
		}
	});
}
