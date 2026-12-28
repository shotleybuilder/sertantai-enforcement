/**
 * The cases page starts filtered by `?agency=<code>` (session
 * 2026-12-28-tenant-dashboard-agencies): the dashboard's and /agencies' links.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen, waitFor, fireEvent } from '@testing-library/svelte';

const nav = vi.hoisted(() => ({ url: new URL('http://localhost/cases') }));

vi.mock('$app/env', () => ({ browser: true }));
vi.mock('$app/state', () => ({
	page: {
		get url() {
			return nav.url;
		}
	}
}));
vi.mock('$lib/query/client', () => ({ queryClient: null }));
vi.mock('$lib/data/loaders', async () => {
	const { writable } = await import('svelte/store');
	return {
		cases: { load: vi.fn(async () => {}), state: writable({ phase: 'complete', error: null }) }
	};
});
vi.mock('$lib/query/cases', async () => {
	const { readable } = await import('svelte/store');
	const recent = new Date(Date.now() - 30 * 86_400_000).toISOString().slice(0, 10);
	const row = (id: string, agency_id: string) => ({
		id,
		case_reference: id,
		regulator_id: id,
		agency_id,
		offence_action_date: recent,
		offence_fine: 1000,
		offence_costs: 100
	});
	const data = [row('C-HSE', 'agency-hse'), row('C-EA', 'agency-ea')];
	return {
		casesKeys: { all: ['cases'] },
		useCasesQuery: () =>
			readable({ data, isLoading: false, isError: false, isSuccess: true, error: null })
	};
});

import CasesPage from './+page.svelte';
import { clearKept } from '$lib/data/http';

const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 });
let fetchMock: ReturnType<typeof vi.fn>;

beforeEach(() => {
	clearKept();
	fetchMock = vi.fn(async () =>
		ok({
			data: [
				{ id: 'agency-hse', code: 'hse', name: 'HSE' },
				{ id: 'agency-ea', code: 'ea', name: 'EA' }
			]
		})
	);
	vi.stubGlobal('fetch', fetchMock);
});

afterEach(() => {
	vi.unstubAllGlobals();
	nav.url = new URL('http://localhost/cases');
});

describe('Cases page ?agency=', () => {
	it('opens filtered to the agency, with a chip', async () => {
		nav.url = new URL('http://localhost/cases?agency=hse');
		render(CasesPage);

		await waitFor(() => expect(screen.getByTestId('agency-chip')).toHaveTextContent(/HSE/));
		expect(screen.getByText(/Showing 1 of 2 cases/)).toBeInTheDocument();
	});

	it('without the parameter, or with an unknown code, shows every case', async () => {
		nav.url = new URL('http://localhost/cases?agency=nope');
		render(CasesPage);

		await waitFor(() => expect(screen.getByText(/Showing 2 of 2 cases/)).toBeInTheDocument());
		expect(screen.queryByTestId('agency-chip')).toBeNull();
	});

	it("the chip's Show all lists every case again", async () => {
		nav.url = new URL('http://localhost/cases?agency=hse');
		render(CasesPage);
		await waitFor(() => expect(screen.getByText(/Showing 1 of 2 cases/)).toBeInTheDocument());

		await fireEvent.click(screen.getByRole('button', { name: 'Show all' }));

		await waitFor(() => expect(screen.getByText(/Showing 2 of 2 cases/)).toBeInTheDocument());
		expect(screen.queryByTestId('agency-chip')).toBeNull();
	});
});
