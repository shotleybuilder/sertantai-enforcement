import { describe, it, expect, vi, afterEach } from 'vitest';
import { adminFetch, signInUrl, API } from './fetch';

describe('adminFetch', () => {
	afterEach(() => vi.unstubAllGlobals());

	it('sends a 401 to sign in, returning to the current page', async () => {
		const assign = vi.fn();
		vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response('', { status: 401 })));
		vi.stubGlobal('window', { location: { pathname: '/admin/cases', search: '?q=1', assign } });

		const response = await adminFetch(`${API}/cases/1`);

		expect(response.status).toBe(401);
		expect(assign).toHaveBeenCalledWith('/oauth2/start?rd=%2Fadmin%2Fcases%3Fq%3D1');
	});

	it('passes any other response through', async () => {
		const assign = vi.fn();
		vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response('{}', { status: 403 })));
		vi.stubGlobal('window', { location: { pathname: '/admin', search: '', assign } });

		expect((await adminFetch(`${API}/x`)).status).toBe(403);
		expect(assign).not.toHaveBeenCalled();
	});

	it('builds the sign-in URL', () => {
		expect(signInUrl('/admin/releases')).toBe('/oauth2/start?rd=%2Fadmin%2Freleases');
	});
});
