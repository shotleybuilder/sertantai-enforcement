/**
 * Where saved views, view groups and column state live: the browser's
 * localStorage, one document per grid (svelte-gridlite-views'
 * `localStorageViewStorage`). The prefix starts with `LOCAL_DATA_PREFIX`, so
 * sign-out (`endSession`) clears them, and carries the session's org, so two
 * people on one browser keep separate views. After sertantai-compliance's
 * `$lib/grid/storage.ts`.
 */

import { localStorageViewStorage, type ViewStorage } from '@shotleybuilder/svelte-gridlite-views';
import { LOCAL_DATA_PREFIX } from '$lib/auth/client';
import type { Session } from '$lib/stores/session';

/** The views' key prefix for a session: its org's first 8 characters, or `anon`. */
export function viewStoragePrefix(session: Session | null): string {
	const slug = session?.org_id?.slice(0, 8) || session?.sub?.slice(0, 8) || 'anon';
	return `${LOCAL_DATA_PREFIX}views:${slug}`;
}

export function viewStorage(session: Session | null): ViewStorage {
	return localStorageViewStorage(viewStoragePrefix(session));
}

/** The view sidebar's own key (its pins and folds), also cleared at sign-out. */
export const sidebarKey = (grid: string) => `${LOCAL_DATA_PREFIX}${grid}-sidebar`;

/**
 * The grid's starting filter for `?agency=`: `agency_id` equals the agency's
 * id, or none.
 */
export function agencyFilters(agencyId: string | null) {
	return agencyId
		? [{ id: 'agency', field: 'agency_id', operator: 'equals' as const, value: agencyId }]
		: [];
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * The grid's starting filter for `?legislation=` (the legislation page's
 * links; session 2026-12-30, legislation links): `legislation_ids` (the laws
 * a record's offences cite) has the id, or none when it isn't a uuid.
 */
export function legislationFilters(id: string | null | undefined) {
	const value = id?.trim() ?? '';
	return UUID.test(value)
		? [
				{
					id: 'legislation',
					field: 'legislation_ids',
					operator: 'jsonb_has_key' as const,
					value: value.toLowerCase()
				}
			]
		: [];
}
