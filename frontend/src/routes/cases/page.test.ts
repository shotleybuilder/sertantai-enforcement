/**
 * The cases page on GridLite (session 2026-12-28, gridlite for cases and
 * notices, pass rule 3): the real grid and HTTP adapter against a fake
 * `/api/grid/cases`, checked by the descriptors they send. `?agency=<code>`
 * (the dashboard's and /agencies' links) starts it filtered.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen, waitFor, fireEvent } from '@testing-library/svelte';
import { fakeGridServer, type FakeGridServer } from '$lib/grid/fake-server';

const nav = vi.hoisted(() => ({ url: new URL('http://localhost/cases') }));

vi.mock('$app/env', () => ({ browser: true }));
vi.mock('$app/state', () => ({
	page: {
		get url() {
			return nav.url;
		}
	}
}));

import CasesPage from './+page.svelte';
import { clearKept } from '$lib/data/http';

let server: FakeGridServer;

beforeEach(() => {
	clearKept();
	localStorage.clear();
	server = fakeGridServer('cases', {
		columns: [
			['id', 'text'],
			['regulator_id', 'text'],
			['offence_action_date', 'date'],
			['agency_id', 'text'],
			['offence_fine', 'number'],
			['url', 'text']
		],
		rows: [
			{
				id: 'c-1',
				regulator_id: 'HSE-1',
				offence_action_date: '2025-03-12',
				agency_id: 'agency-hse',
				offence_fine: 1500,
				url: 'https://example.org/case/1'
			},
			{
				id: 'c-2',
				regulator_id: 'EA-1',
				offence_action_date: '2024-01-02',
				agency_id: 'agency-ea',
				offence_fine: null,
				url: null
			}
		]
	});
	vi.stubGlobal('fetch', server.fetch);
});

afterEach(() => {
	vi.unstubAllGlobals();
	nav.url = new URL('http://localhost/cases');
});

describe('Cases page', () => {
	it('asks the server for a page of cases, newest first, and labels them', async () => {
		render(CasesPage);

		await waitFor(() => expect(screen.getByText('HSE-1')).toBeInTheDocument());
		const flat = server.last('flat');
		expect(flat.sorting).toEqual([{ column: 'offence_action_date', direction: 'desc' }]);
		expect(flat.pageSize).toBe(25);
		expect(flat.filters ?? []).toEqual([]);

		expect(screen.getByText('12 Mar 2025')).toBeInTheDocument();
		expect(screen.getByText('£1,500.00')).toBeInTheDocument();
		expect(screen.getAllByText('HSE').length).toBeGreaterThan(0);
		expect(screen.getByRole('link', { name: 'Source' })).toHaveAttribute(
			'href',
			'https://example.org/case/1'
		);
	});

	it('?agency= starts it filtered to the agency, with a chip', async () => {
		nav.url = new URL('http://localhost/cases?agency=hse');
		render(CasesPage);

		await waitFor(() => expect(screen.getByTestId('agency-chip')).toHaveTextContent(/HSE/));
		await waitFor(() =>
			expect(server.last('flat').filters).toEqual([
				expect.objectContaining({ field: 'agency_id', operator: 'equals', value: 'agency-hse' })
			])
		);
	});

	it('an unknown code opens unfiltered, with no chip', async () => {
		nav.url = new URL('http://localhost/cases?agency=nope');
		render(CasesPage);

		await waitFor(() => expect(server.requests('flat').length).toBeGreaterThan(0));
		expect(server.last('flat').filters ?? []).toEqual([]);
		expect(screen.queryByTestId('agency-chip')).toBeNull();
	});

	it("the chip's Show all clears the filter", async () => {
		nav.url = new URL('http://localhost/cases?agency=hse');
		render(CasesPage);
		await waitFor(() => expect(screen.getByTestId('agency-chip')).toBeInTheDocument());
		await waitFor(() => expect(server.last('flat').filters).toHaveLength(1));

		await fireEvent.click(screen.getByRole('button', { name: 'Show all' }));

		await waitFor(() => expect(server.last('flat').filters ?? []).toEqual([]));
		expect(screen.queryByTestId('agency-chip')).toBeNull();
	});
});
