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

describe('Cases by legislation', () => {
	const LAW = '3f2504e0-4f89-11d3-9a0c-0305e82c3301';

	it('?legislation= starts it filtered to that law, with its title in a chip', async () => {
		const grid = server.fetch;
		vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
			const url = new URL(typeof input === 'string' ? input : input.toString(), 'http://localhost');
			return url.pathname === '/api/tables/legislation'
				? Promise.resolve(
						new Response(
							JSON.stringify([
								{ id: LAW, legislation_title: 'Health and Safety at Work etc. Act' }
							]),
							{ status: 200, headers: { 'content-type': 'application/json' } }
						)
					)
				: grid(input, init);
		});
		nav.url = new URL(`http://localhost/cases?legislation=${LAW}`);
		render(CasesPage);

		await waitFor(() =>
			expect(screen.getByTestId('legislation-chip')).toHaveTextContent(
				'Legislation: Health and Safety at Work etc. Act'
			)
		);
		await waitFor(() =>
			expect(server.last('flat').filters).toEqual([
				expect.objectContaining({ field: 'legislation_ids', operator: 'jsonb_has_key', value: LAW })
			])
		);
		await waitFor(() =>
			expect(server.last('totals').filters).toEqual([
				expect.objectContaining({ field: 'legislation_ids', value: LAW })
			])
		);

		await fireEvent.click(screen.getByRole('button', { name: 'Show all' }));
		await waitFor(() => expect(server.last('flat').filters ?? []).toEqual([]));
		expect(screen.queryByTestId('legislation-chip')).toBeNull();
	});

	it("the chip falls back when the law's title can't load", async () => {
		nav.url = new URL(`http://localhost/cases?legislation=${LAW}`);
		render(CasesPage);

		await waitFor(() =>
			expect(screen.getByTestId('legislation-chip')).toHaveTextContent('Legislation: selected law')
		);
		await waitFor(() => expect(server.last('flat').filters).toHaveLength(1));
	});

	it('a value that is not an id opens unfiltered, with no chip', async () => {
		nav.url = new URL('http://localhost/cases?legislation=hswa-1974');
		render(CasesPage);

		await waitFor(() => expect(server.requests('flat').length).toBeGreaterThan(0));
		expect(server.last('flat').filters ?? []).toEqual([]);
		expect(screen.queryByTestId('legislation-chip')).toBeNull();
	});
});

describe('Cases totals strip', () => {
	const strip = () => screen.getByTestId('totals');

	it("shows the server's count, fines and costs for the grid's rows", async () => {
		server = fakeGridServer('cases', {
			columns: [
				['id', 'text'],
				['regulator_id', 'text'],
				['agency_id', 'text']
			],
			rows: [],
			totals: () => ({ count: 7412, sums: { offence_fine: 1250000.5, offence_costs: 30000 } })
		});
		vi.stubGlobal('fetch', server.fetch);
		render(CasesPage);

		await waitFor(() => expect(strip()).toHaveTextContent('7,412'));
		expect(strip()).toHaveTextContent('£1,250,000.50');
		expect(strip()).toHaveTextContent('£30,000.00');
		expect(server.last('totals').filters ?? []).toEqual([]);
	});

	it('?agency= sends the agency filter; Show all sends none', async () => {
		nav.url = new URL('http://localhost/cases?agency=hse');
		render(CasesPage);

		await waitFor(() =>
			expect(server.last('totals').filters).toEqual([
				expect.objectContaining({ field: 'agency_id', operator: 'equals', value: 'agency-hse' })
			])
		);

		await fireEvent.click(screen.getByRole('button', { name: 'Show all' }));
		await waitFor(() => expect(server.last('totals').filters ?? []).toEqual([]));
	});

	it('a late answer to an older request is dropped', async () => {
		let releaseFirst: (body: unknown) => void = () => {};
		server = fakeGridServer('cases', {
			columns: [
				['id', 'text'],
				['agency_id', 'text']
			],
			rows: [],
			totals: (d) =>
				Array.isArray(d.filters) && d.filters.length > 0
					? new Promise((resolve) => (releaseFirst = resolve))
					: { count: 2, sums: {} }
		});
		vi.stubGlobal('fetch', server.fetch);
		nav.url = new URL('http://localhost/cases?agency=hse');
		render(CasesPage);

		await waitFor(() => expect(server.requests('totals')).toHaveLength(1));
		await fireEvent.click(screen.getByRole('button', { name: 'Show all' }));
		await waitFor(() => expect(strip()).toHaveTextContent(/Cases\s*2(?!\d)/));

		releaseFirst({ count: 999, sums: {} });
		await new Promise((r) => setTimeout(r, 50));
		expect(strip()).toHaveTextContent(/Cases\s*2(?!\d)/);
		expect(strip()).not.toHaveTextContent('999');
	});
});
