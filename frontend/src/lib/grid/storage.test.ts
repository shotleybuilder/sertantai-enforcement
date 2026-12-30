import { describe, expect, it } from 'vitest';
import { agencyFilters, legislationFilters, sidebarKey, viewStoragePrefix } from './storage';
import { LOCAL_DATA_PREFIX } from '$lib/auth/client';

const session = {
	sub: 'user-1234567890',
	org_id: 'org-abcdefghij',
	role: 'member' as const,
	name: null,
	email: null,
	org_name: null
};

describe('grid storage', () => {
	it('keys views by org, under the prefix sign-out clears', () => {
		expect(viewStoragePrefix(session)).toBe(`${LOCAL_DATA_PREFIX}views:org-abcd`);
		expect(viewStoragePrefix(null)).toBe(`${LOCAL_DATA_PREFIX}views:anon`);
		expect(sidebarKey('cases').startsWith(LOCAL_DATA_PREFIX)).toBe(true);
	});

	it('turns ?agency= into an agency_id filter, or none', () => {
		expect(agencyFilters('a-1')).toEqual([
			{ id: 'agency', field: 'agency_id', operator: 'equals', value: 'a-1' }
		]);
		expect(agencyFilters(null)).toEqual([]);
	});

	it('turns ?legislation= into a legislation_ids filter, only for a uuid', () => {
		const id = '3F2504E0-4F89-11D3-9A0C-0305E82C3301';
		expect(legislationFilters(id)).toEqual([
			{
				id: 'legislation',
				field: 'legislation_ids',
				operator: 'jsonb_has_key',
				value: id.toLowerCase()
			}
		]);
		for (const bad of [null, undefined, '', 'act-1', `${id}'; drop`]) {
			expect(legislationFilters(bad)).toEqual([]);
		}
	});
});
