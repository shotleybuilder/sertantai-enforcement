import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { get } from 'svelte/store';
import { signOut } from './signout';
import { LOCAL_DATA_PREFIX } from './client';
import { session } from '$lib/stores/session';

const assign = vi.fn();

beforeEach(() => {
	vi.stubGlobal('location', { ...window.location, assign });
	session.set({
		sub: 'u1',
		org_id: 'o1',
		role: 'member',
		name: null,
		email: 'user@example.com',
		org_name: null
	});
	localStorage.setItem(`${LOCAL_DATA_PREFIX}cases`, '[]');
});

afterEach(() => {
	vi.unstubAllGlobals();
	assign.mockReset();
	localStorage.clear();
});

describe('signOut (C15)', () => {
	it("POSTs the hub's logout with credentials, clears the session and goes to the hub", async () => {
		const fetchMock = vi.fn().mockResolvedValue(new Response(null, { status: 204 }));
		vi.stubGlobal('fetch', fetchMock);

		await signOut();

		expect(fetchMock).toHaveBeenCalledWith('http://localhost:4006/api/auth/logout', {
			method: 'POST',
			credentials: 'include'
		});
		expect(get(session)).toBeNull();
		expect(localStorage.getItem(`${LOCAL_DATA_PREFIX}cases`)).toBeNull();
		expect(assign).toHaveBeenCalledWith('http://localhost:5173');
	});

	it('still clears and leaves when the hub is unreachable', async () => {
		vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new TypeError('network')));

		await signOut();

		expect(get(session)).toBeNull();
		expect(assign).toHaveBeenCalledWith('http://localhost:5173');
	});
});
