/**
 * The notices page on GridLite (session 2026-12-28, gridlite for cases and
 * notices, pass rule 3): the real grid and HTTP adapter against a fake
 * `/api/grid/notices`, checked by the descriptors they send. It pages through
 * every notice (no 5,000 cap, no default window), newest `date` first, and
 * `?agency=<code>` starts it filtered.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen, waitFor, fireEvent } from '@testing-library/svelte';
import { fakeGridServer, type FakeGridServer } from '$lib/grid/fake-server';

const nav = vi.hoisted(() => ({ url: new URL('http://localhost/notices') }));

vi.mock('$app/env', () => ({ browser: true }));
vi.mock('$app/state', () => ({
	page: {
		get url() {
			return nav.url;
		}
	}
}));

import NoticesPage from './+page.svelte';
import { clearKept } from '$lib/data/http';

let server: FakeGridServer;

beforeEach(() => {
	clearKept();
	localStorage.clear();
	server = fakeGridServer('notices', {
		columns: [
			['id', 'text'],
			['regulator_id', 'text'],
			['date', 'date'],
			['agency_id', 'text'],
			['offence_action_type', 'text'],
			['url', 'text']
		],
		rows: [
			{
				id: 'n-1',
				regulator_id: 'FRA-1',
				date: '2026-11-02',
				agency_id: 'agency-hse',
				offence_action_type: 'Improvement Notice',
				url: null
			}
		]
	});
	vi.stubGlobal('fetch', server.fetch);
});

afterEach(() => {
	vi.unstubAllGlobals();
	nav.url = new URL('http://localhost/notices');
});

describe('Notices page', () => {
	it('asks for a page of every notice, newest date first, with no window or cap', async () => {
		render(NoticesPage);

		await waitFor(() => expect(screen.getByText('FRA-1')).toBeInTheDocument());
		const flat = server.last('flat');
		expect(flat.sorting).toEqual([{ column: 'date', direction: 'desc' }]);
		expect(flat.pageSize).toBe(25);
		expect(flat.filters ?? []).toEqual([]);
		expect(screen.getByText('2 Nov 2026')).toBeInTheDocument();
		expect(screen.queryByText(/5,000/)).toBeNull();
	});

	it('?agency= starts it filtered, and Show all clears it', async () => {
		nav.url = new URL('http://localhost/notices?agency=HSE');
		render(NoticesPage);

		await waitFor(() => expect(screen.getByTestId('agency-chip')).toHaveTextContent(/HSE/));
		await waitFor(() =>
			expect(server.last('flat').filters).toEqual([
				expect.objectContaining({ field: 'agency_id', operator: 'equals', value: 'agency-hse' })
			])
		);

		await fireEvent.click(screen.getByRole('button', { name: 'Show all' }));

		await waitFor(() => expect(server.last('flat').filters ?? []).toEqual([]));
		expect(screen.queryByTestId('agency-chip')).toBeNull();
	});
});
