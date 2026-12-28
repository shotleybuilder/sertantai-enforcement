/**
 * The dashboard (session 2026-12-28-tenant-dashboard-agencies): all-time
 * totals, a "By regulator" table whose links filter the lists, three section
 * cards a row, and no period select.
 */
import { describe, it, expect, vi } from 'vitest';
import { render, screen, within } from '@testing-library/svelte';

vi.mock('$app/env', () => ({ browser: true }));
vi.mock('$lib/query/dashboard', async () => {
	const { readable } = await import('svelte/store');
	const data = {
		stats: { total_cases: 7414, total_notices: 60754 },
		recent_activity: [],
		agency_stats: [
			{
				agency_id: 'a1',
				agency_code: 'hse',
				agency_name: 'Health and Safety Executive',
				case_count: 0,
				notice_count: 0,
				all_case_count: 6526,
				all_notice_count: 40733,
				all_total_fines: '1000000',
				latest_case_date: '2025-10-20',
				latest_notice_date: '2026-11-07'
			},
			{
				agency_id: 'a2',
				agency_code: 'fra',
				agency_name: 'Fire and Rescue',
				case_count: 0,
				notice_count: 0,
				all_case_count: 0,
				all_notice_count: 14598,
				all_total_fines: 0,
				latest_case_date: null,
				latest_notice_date: '2026-12-01'
			}
		]
	};
	return {
		useDashboardStats: () => readable({ data, isLoading: false, isError: false, error: null })
	};
});

import Dashboard from './+page.svelte';

describe('Dashboard', () => {
	it('shows the all-time totals and no period select', () => {
		render(Dashboard);
		const totals = screen.getByTestId('totals');
		expect(within(totals).getByText('7,414')).toBeInTheDocument();
		expect(within(totals).getByText('60,754')).toBeInTheDocument();
		expect(within(totals).getByText('£1,000,000')).toBeInTheDocument();
		expect(screen.queryByRole('combobox')).toBeNull();
	});

	it('lists each regulator with links that filter the lists', () => {
		render(Dashboard);
		const table = screen.getByTestId('regulators');
		const hse = within(table).getByRole('row', { name: /Health and Safety Executive/ });
		expect(within(hse).getByRole('link', { name: 'Cases' }).getAttribute('href')).toBe(
			'/cases?agency=hse'
		);
		expect(within(hse).getByRole('link', { name: 'Notices' }).getAttribute('href')).toBe(
			'/notices?agency=hse'
		);
		// FRA has no cases: no Cases link
		const fra = within(table).getByRole('row', { name: /Fire and Rescue/ });
		expect(within(fra).queryByRole('link', { name: 'Cases' })).toBeNull();
	});

	it('has the six section cards, three a row', () => {
		render(Dashboard);
		const sections = screen.getByTestId('sections');
		expect(sections.className).toMatch(/lg:grid-cols-3/);
		expect(within(sections).getAllByRole('link')).toHaveLength(6);
	});
});
