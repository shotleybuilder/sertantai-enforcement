/**
 * TanStack Query functions for releases (admin-production-split.md §4.4, step 6c).
 *
 * A release copies the working copy (`workbench`) into the published copy
 * (`public`): draft → checks → approved (auto, or by a person) → published.
 * The API is /api/admin/releases and /api/admin/release-holds (admin image only).
 */

import { createQuery, createMutation } from '@tanstack/svelte-query';
import { queryClient } from '$lib/query/client';
import { PUBLIC_API_URL } from '$env/static/public';
import { adminFetch } from '$lib/admin/fetch';

export type ReleaseStatus =
	| 'draft'
	| 'checking'
	| 'checks_failed'
	| 'awaiting_approval'
	| 'approved'
	| 'rejected'
	| 'publishing'
	| 'published'
	| 'failed'
	| 'rolled_back';

export type CheckResult = 'pass' | 'warn' | 'fail';

export interface CheckOutcome {
	result: CheckResult;
	detail: Record<string, unknown>;
}

export interface Release {
	id: string;
	status: ReleaseStatus;
	watermark: string | null;
	items_hash: string | null;
	counts: Record<string, Record<string, number>> | null;
	check_results: Record<string, CheckOutcome> | null;
	check_set_version: number | null;
	sample_seed: number | null;
	drafted_by_login: string | null;
	approved_by_login: string | null;
	approved_at: string | null;
	rejected_by_login: string | null;
	rejected_at: string | null;
	published_at: string | null;
	error: string | null;
	rolled_back_at: string | null;
	rolled_back_by_login: string | null;
	inserted_at: string;
	updated_at: string;
}

export interface SampleEntry {
	row_id: string;
	op: 'upsert' | 'delete';
	row: Record<string, unknown>;
	/** The published row it replaces; null for a new row. */
	before: Record<string, unknown> | null;
}

export interface ReleaseDetail extends Release {
	sample: Record<string, SampleEntry[]>;
}

export interface ReleaseHold {
	id: string;
	source_table: string;
	row_id: string;
	status: 'active' | 'cleared';
	release_id: string;
	released_in_id: string | null;
	cleared_by_login: string | null;
	cleared_at: string | null;
	inserted_at: string;
}

export type ReleaseAction = 'checks' | 'approve' | 'reject' | 'rollback';

const base = () => `${PUBLIC_API_URL}/api/admin`;

export const releasesKeys = {
	all: ['releases'] as const,
	list: () => [...releasesKeys.all, 'list'] as const,
	detail: (id: string) => [...releasesKeys.all, 'detail', id] as const,
	holds: () => [...releasesKeys.all, 'holds'] as const
};

/** Fetches JSON from the API and unwraps `{success, data}`; throws the API's error. */
async function request<T>(path: string, init?: Parameters<typeof fetch>[1]): Promise<T> {
	const response = await adminFetch(`${base()}${path}`, {
		...init,
		headers: { 'Content-Type': 'application/json', ...(init?.headers ?? {}) }
	});

	const body = await response.json().catch(() => ({}));

	if (!response.ok || body.success === false) {
		throw new Error(body.error || `HTTP ${response.status}: ${response.statusText}`);
	}

	return body.data as T;
}

export const fetchReleases = () => request<Release[]>('/releases');
export const fetchRelease = (id: string) => request<ReleaseDetail>(`/releases/${id}`);
export const fetchHolds = () => request<ReleaseHold[]>('/release-holds');
export const draftRelease = () => request<Release>('/releases', { method: 'POST' });

/** checks, approve and reject return the release; rollback returns `{job_id}`. */
export const releaseAction = (id: string, action: ReleaseAction) =>
	request<Release | { job_id: number }>(`/releases/${id}/${action}`, { method: 'POST' });

export const clearHold = (id: string) =>
	request<ReleaseHold>(`/release-holds/${id}/clear`, { method: 'POST' });

/** A release still moving on its own (checks or Publish running): poll it. */
export const isInFlight = (status: ReleaseStatus | undefined) =>
	status === 'checking' || status === 'approved' || status === 'publishing';

/** The actions a person can take on a release in this status. */
export function availableActions(status: ReleaseStatus): ReleaseAction[] {
	switch (status) {
		case 'draft':
			return ['checks'];
		case 'awaiting_approval':
			return ['approve', 'reject'];
		case 'published':
			return ['rollback'];
		default:
			return [];
	}
}

/** The fields of a sample entry whose value differs from the published row. */
export function changedFields(entry: SampleEntry): string[] {
	if (!entry.before) return [];
	const keys = new Set([...Object.keys(entry.row), ...Object.keys(entry.before)]);
	return [...keys]
		.filter((k) => k !== 'updated_at')
		.filter((k) => JSON.stringify(entry.row[k]) !== JSON.stringify(entry.before?.[k]))
		.sort();
}

export function useReleasesQuery() {
	return createQuery({
		queryKey: releasesKeys.list(),
		queryFn: fetchReleases,
		refetchInterval: (query) => (query.state.data?.some((r) => isInFlight(r.status)) ? 3000 : false)
	});
}

export function useReleaseQuery(id: string) {
	return createQuery({
		queryKey: releasesKeys.detail(id),
		queryFn: () => fetchRelease(id),
		refetchInterval: (query) => (isInFlight(query.state.data?.status) ? 3000 : false)
	});
}

export function useHoldsQuery() {
	return createQuery({ queryKey: releasesKeys.holds(), queryFn: fetchHolds });
}

export function useDraftMutation() {
	return createMutation({
		mutationFn: draftRelease,
		onSuccess: () => queryClient?.invalidateQueries({ queryKey: releasesKeys.all })
	});
}

export function useReleaseActionMutation() {
	return createMutation({
		mutationFn: ({ id, action }: { id: string; action: ReleaseAction }) =>
			releaseAction(id, action),
		onSuccess: () => queryClient?.invalidateQueries({ queryKey: releasesKeys.all })
	});
}

export function useClearHoldMutation() {
	return createMutation({
		mutationFn: clearHold,
		onSuccess: () => queryClient?.invalidateQueries({ queryKey: releasesKeys.holds() })
	});
}
