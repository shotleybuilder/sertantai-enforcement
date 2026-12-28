/**
 * The notices page loads progressively (session 2026-12-04, HTTP loads; pass
 * rule 4): the default window on mount, the cap message keeping the rows, and
 * Clear going back to the default window.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen, fireEvent, waitFor } from '@testing-library/svelte';
import NoticesPage from './+page.svelte';
import { clearKept } from '$lib/data/http';

vi.mock('$app/env', () => ({ browser: true }));
const nav = vi.hoisted(() => ({ url: new URL('http://localhost/notices') }));
vi.mock('$app/state', () => ({
	page: {
		get url() {
			return nav.url;
		}
	}
}));

const ok = (body: unknown) => new Response(JSON.stringify(body), { status: 200 });
const notice = (id: string) => ({
	id,
	regulator_id: id,
	notice_date: '2026-06-01',
	agency_id: 'a1',
	offender_id: 'o1',
	offence_action_type: 'Improvement Notice'
});

let fetchMock: ReturnType<typeof vi.fn>;

beforeEach(() => {
	clearKept();
	fetchMock = vi.fn();
	vi.stubGlobal('fetch', fetchMock);
});

afterEach(() => {
	vi.unstubAllGlobals();
	nav.url = new URL('http://localhost/notices');
});

describe('Notices page', () => {
	it('opens on the default window', async () => {
		fetchMock.mockResolvedValue(ok({ count: 1, capped: false, rows: [notice('N-1')] }));
		render(NoticesPage);

		await waitFor(() =>
			expect(screen.getByTestId('notices-scope')).toHaveTextContent(
				/1 notices from the last 12 months/
			)
		);
		expect(fetchMock.mock.calls[0][0]).toBe('http://localhost:4002/api/notices');
	});

	it('a capped search shows the count and keeps the rows; Clear goes back', async () => {
		fetchMock
			.mockResolvedValueOnce(ok({ count: 1, capped: false, rows: [notice('N-1')] }))
			.mockResolvedValueOnce(ok({ count: 9000, capped: true, rows: [] }))
			.mockResolvedValueOnce(ok({ count: 1, capped: false, rows: [notice('N-1')] }));
		render(NoticesPage);
		await waitFor(() => expect(screen.getByTestId('notices-scope')).toBeInTheDocument());

		await fireEvent.input(screen.getByLabelText(/Notice Date From/), {
			target: { value: '2000-01-01' }
		});
		await fireEvent.change(screen.getByLabelText(/Notice Date From/));

		await waitFor(() =>
			expect(screen.getByTestId('notices-capped')).toHaveTextContent(/9,000 notices match/)
		);
		expect(fetchMock.mock.calls[1][0]).toBe('http://localhost:4002/api/notices?from=2000-01-01');
		expect(screen.getByTestId('notices-scope')).toHaveTextContent(/last 12 months/);

		await fireEvent.click(screen.getByText('Clear All'));
		await waitFor(() => expect(screen.queryByTestId('notices-capped')).not.toBeInTheDocument());
		// The default window is still held in memory, so Clear makes no request.
		expect(fetchMock).toHaveBeenCalledTimes(2);
		expect(screen.getByTestId('notices-scope')).toHaveTextContent(/last 12 months/);
	});

	it('?agency=<code> opens filtered to that agency, with a chip', async () => {
		nav.url = new URL('http://localhost/notices?agency=hse');
		fetchMock.mockImplementation(async (url: string) =>
			url.includes('/api/agencies')
				? ok({ data: [{ id: 'agency-hse', code: 'hse', name: 'HSE' }] })
				: ok({ count: 1, capped: false, rows: [notice('N-1')] })
		);
		render(NoticesPage);

		await waitFor(() => expect(screen.getByTestId('agency-chip')).toHaveTextContent(/HSE/));
		const noticeCalls = fetchMock.mock.calls
			.map((c) => String(c[0]))
			.filter((u) => u.includes('/api/notices'));
		expect(noticeCalls).toEqual(['http://localhost:4002/api/notices?agency=agency-hse']);
	});

	it('an unknown ?agency= code opens the default window', async () => {
		nav.url = new URL('http://localhost/notices?agency=nope');
		fetchMock.mockImplementation(async (url: string) =>
			url.includes('/api/agencies')
				? ok({ data: [{ id: 'agency-hse', code: 'hse', name: 'HSE' }] })
				: ok({ count: 1, capped: false, rows: [notice('N-1')] })
		);
		render(NoticesPage);

		await waitFor(() => expect(screen.getByTestId('notices-scope')).toBeInTheDocument());
		expect(screen.queryByTestId('agency-chip')).toBeNull();
		expect(fetchMock.mock.calls.map((c) => String(c[0]))).toContain(
			'http://localhost:4002/api/notices'
		);
	});

	it("the chip's Show all searches again without the agency", async () => {
		nav.url = new URL('http://localhost/notices?agency=hse');
		fetchMock.mockImplementation(async (url: string) =>
			url.includes('/api/agencies')
				? ok({ data: [{ id: 'agency-hse', code: 'hse', name: 'HSE' }] })
				: ok({ count: 1, capped: false, rows: [notice('N-1')] })
		);
		render(NoticesPage);
		await waitFor(() => expect(screen.getByTestId('agency-chip')).toBeInTheDocument());

		await fireEvent.click(screen.getByRole('button', { name: 'Show all' }));

		await waitFor(() => expect(screen.queryByTestId('agency-chip')).toBeNull());
		const noticeCalls = fetchMock.mock.calls
			.map((c) => String(c[0]))
			.filter((u) => u.includes('/api/notices'));
		expect(noticeCalls.at(-1)).toBe('http://localhost:4002/api/notices');
	});
});
