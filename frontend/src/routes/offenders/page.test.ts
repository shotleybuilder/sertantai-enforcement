/**
 * The offenders page on GridLite (session 2026-12-28, gridlite for the other
 * tables, pass rule 3): the real grid and HTTP adapter against a fake
 * `/api/grid/offenders`. With no agency column it neither loads the agencies
 * nor reads `?agency=`.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/svelte';
import { fakeGridServer, type FakeGridServer } from '$lib/grid/fake-server';

const nav = vi.hoisted(() => ({ url: new URL('http://localhost/offenders') }));

vi.mock('$app/env', () => ({ browser: true }));
vi.mock('$app/state', () => ({
	page: {
		get url() {
			return nav.url;
		}
	}
}));

import OffendersPage from './+page.svelte';
import { clearKept } from '$lib/data/http';

let server: FakeGridServer;
let fetchSpy: ReturnType<typeof vi.fn>;

beforeEach(() => {
	clearKept();
	localStorage.clear();
	server = fakeGridServer('offenders', {
		columns: [
			['id', 'text'],
			['name', 'text'],
			['total_cases', 'number'],
			['total_notices', 'number'],
			['total_fines', 'number']
		],
		rows: [{ id: 'o-1', name: 'Acme Ltd', total_cases: 3, total_notices: 1, total_fines: 25000 }]
	});
	fetchSpy = vi.fn(server.fetch);
	vi.stubGlobal('fetch', fetchSpy);
});

afterEach(() => {
	vi.unstubAllGlobals();
	nav.url = new URL('http://localhost/offenders');
});

describe('Offenders page', () => {
	it('asks for a page of offenders by total fines, with their totals', async () => {
		render(OffendersPage);

		await waitFor(() => expect(screen.getByText('Acme Ltd')).toBeInTheDocument());
		const flat = server.last('flat');
		expect(flat.sorting).toEqual([{ column: 'total_fines', direction: 'desc' }]);
		expect(flat.pageSize).toBe(25);
		expect(screen.getByText('£25,000.00')).toBeInTheDocument();
	});

	it('ignores ?agency= and never loads the agencies', async () => {
		nav.url = new URL('http://localhost/offenders?agency=hse');
		render(OffendersPage);

		await waitFor(() => expect(server.requests('flat').length).toBeGreaterThan(0));
		expect(server.last('flat').filters ?? []).toEqual([]);
		expect(screen.queryByTestId('agency-chip')).toBeNull();
		const paths = fetchSpy.mock.calls.map(
			([input]) => new URL(String(input), 'http://localhost').pathname
		);
		expect(paths).not.toContain('/api/agencies');
	});
});
