/**
 * /reports/agencies: cases, fines and notice counts per regulator, from the
 * cases table and one `/api/notices?agency=` count per agency.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen, waitFor, within } from '@testing-library/svelte';
import AgenciesPage from './+page.svelte';
import { clearKept } from '$lib/data/http';
import { casesStore } from '$lib/stores/cases';
import { cases as casesLoader } from '$lib/data/loaders';
import { initialLoadState } from '$lib/data/tables';

vi.mock('$app/env', () => ({ browser: true }));

const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 });
const caseRow = (id: string, agency: string, fine: string) => ({
	id,
	regulator_id: id,
	agency_id: agency,
	offender_id: 'o1',
	offence_fine: fine,
	offence_result: 'Guilty',
	offence_action_date: '2026-06-01'
});

let fetchMock: ReturnType<typeof vi.fn>;
let casesStatus = 200;

function respond(url: string) {
	if (url.endsWith('/api/tables/cases'))
		return casesStatus === 200
			? ok([
					caseRow('c1', 'a1', '2000.00'),
					caseRow('c2', 'a1', '1000.00'),
					caseRow('c3', 'a2', '500.00')
				])
			: new Response('boom', { status: casesStatus });
	if (url.endsWith('/api/agencies'))
		return ok({
			data: [
				{ id: 'a1', code: 'hse', name: 'Health and Safety Executive' },
				{ id: 'a2', code: 'ea', name: 'Environment Agency' }
			]
		});
	if (url.endsWith('/api/notices?agency=a1')) return ok({ count: 31885, capped: true, rows: [] });
	if (url.endsWith('/api/notices?agency=a2')) return new Response('boom', { status: 500 });
	return new Response('not found', { status: 404 });
}

beforeEach(() => {
	clearKept();
	casesStatus = 200;
	casesStore.set([]);
	casesLoader.state.set({ ...initialLoadState });
	fetchMock = vi.fn((input: RequestInfo | URL) => Promise.resolve(respond(String(input))));
	vi.stubGlobal('fetch', fetchMock);
});

afterEach(() => vi.unstubAllGlobals());

const row = (name: string) => screen.getByRole('row', { name: new RegExp(name) });

describe('Agency Performance page', () => {
	it('shows each regulator with its cases, fines and notice count', async () => {
		render(AgenciesPage);

		await screen.findByRole('row', { name: /Health and Safety Executive/ });
		await waitFor(() =>
			expect(within(row('Health and Safety Executive')).getByText('31,885')).toBeTruthy()
		);

		const hse = within(row('Health and Safety Executive'));
		expect(hse.getByText('2')).toBeTruthy();
		expect(hse.getByText('£3,000')).toBeTruthy();
		expect(hse.getByText('£1,500')).toBeTruthy();
		expect(hse.getByText('66.7%')).toBeTruthy();
	});

	it('shows a dash for a notice count that failed, and keeps the page', async () => {
		render(AgenciesPage);

		await screen.findByRole('row', { name: /Environment Agency/ });
		await waitFor(() => expect(within(row('Environment Agency')).getByText('—')).toBeTruthy());
		// one case: the total and the average are both £500
		expect(within(row('Environment Agency')).getAllByText('£500')).toHaveLength(2);
		expect(screen.queryByText('Error Loading Data')).toBeNull();
	});

	it('asks for each agency notice count once, over all time', async () => {
		render(AgenciesPage);

		await screen.findByRole('row', { name: /Environment Agency/ });
		await waitFor(() =>
			expect(
				fetchMock.mock.calls.map((c) => String(c[0])).filter((u) => u.includes('/api/notices'))
			).toHaveLength(2)
		);
		const noticeUrls = fetchMock.mock.calls
			.map((c) => String(c[0]))
			.filter((u) => u.includes('/api/notices'));
		expect(noticeUrls.every((u) => /\/api\/notices\?agency=a[12]$/.test(u))).toBe(true);
	});

	it('shows the error when the cases fail to load', async () => {
		casesStatus = 500;
		render(AgenciesPage);

		expect(await screen.findByText('Error Loading Data')).toBeTruthy();
	});
});
