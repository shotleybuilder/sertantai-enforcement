/**
 * /reports opened directly (#49): with nothing loaded yet, the page loads the
 * cases itself, and names its agency filter from the agencies.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen, waitFor, within } from '@testing-library/svelte';
import { createTestQueryClient } from '../../../tests/test-utils';
import ReportsPage from './+page.svelte';
import { clearKept } from '$lib/data/http';
import { casesStore } from '$lib/stores/cases';
import { cases as casesLoader } from '$lib/data/loaders';
import { initialLoadState } from '$lib/data/tables';

vi.mock('$app/env', () => ({ browser: true }));
vi.mock('$app/navigation', () => ({ goto: vi.fn() }));
// jsdom has no canvas for echarts
vi.mock('$lib/components/reports/charts/LineChart.svelte', async () => ({
	default: (await import('../../../tests/mocks/ChartStub.svelte')).default
}));
vi.mock('$lib/components/reports/charts/BarChart.svelte', async () => ({
	default: (await import('../../../tests/mocks/ChartStub.svelte')).default
}));
vi.mock('$lib/components/reports/charts/PieChart.svelte', async () => ({
	default: (await import('../../../tests/mocks/ChartStub.svelte')).default
}));

const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 });
const caseRow = (id: string, fine: string) => ({
	id,
	regulator_id: id,
	agency_id: 'a1',
	offender_id: 'o1',
	offence_fine: fine,
	offence_result: 'Guilty',
	offence_action_date: '2026-06-01'
});

let fetchMock: ReturnType<typeof vi.fn>;

function respond(url: string) {
	if (url.endsWith('/api/tables/cases'))
		return ok([caseRow('c1', '2000.00'), caseRow('c2', '500.00')]);
	if (url.endsWith('/api/tables/offenders')) return ok([{ id: 'o1', name: 'Acme Ltd' }]);
	if (url.endsWith('/api/agencies'))
		return ok({ data: [{ id: 'a1', code: 'hse', name: 'Health and Safety Executive' }] });
	return new Response('not found', { status: 404 });
}

beforeEach(() => {
	clearKept();
	casesStore.set([]);
	casesLoader.state.set({ ...initialLoadState });
	fetchMock = vi.fn((input: RequestInfo | URL) => Promise.resolve(respond(String(input))));
	vi.stubGlobal('fetch', fetchMock);
});

afterEach(() => vi.unstubAllGlobals());

const renderPage = () =>
	render(ReportsPage, { context: new Map([['$$_queryClient', createTestQueryClient()]]) });

const urls = () => fetchMock.mock.calls.map((c) => String(c[0]));

describe('Reports page, opened directly', () => {
	it('loads the cases itself and shows the real totals', async () => {
		renderPage();

		const total = await screen.findByText('Total Cases');
		await waitFor(() => expect(within(total.parentElement!).getByText('2')).toBeTruthy());
		expect(screen.getByText('£2,500')).toBeTruthy();
		expect(urls().filter((u) => u.endsWith('/api/tables/cases'))).toHaveLength(1);
	});

	it('lists the agencies by name in the agency filter', async () => {
		renderPage();

		const select = await screen.findByLabelText('Agency');
		await waitFor(() =>
			expect(
				within(select).getByRole('option', { name: 'Health and Safety Executive' })
			).toBeTruthy()
		);
		expect(
			(
				within(select).getByRole('option', {
					name: 'Health and Safety Executive'
				}) as HTMLOptionElement
			).value
		).toBe('a1');
	});

	it('links only to report pages that exist (sectors are in the offenders report)', async () => {
		renderPage();

		await screen.findByText('Specialized Reports');
		const hrefs = screen
			.getAllByRole('link')
			.map((a) => a.getAttribute('href'))
			.filter((h) => h?.startsWith('/reports/'));
		expect(hrefs).toEqual(['/reports/offenders', '/reports/agencies']);
		expect(screen.getByText('Industries, top offenders and repeat offenders')).toBeTruthy();
	});
});
