/**
 * The dashboard's recent activity as a plain table (session 2026-12-28,
 * gridlite for the other tables, pass rule 3).
 */
import { describe, it, expect } from 'vitest';
import { render, screen, within } from '@testing-library/svelte';
import RecentActivityTable from './RecentActivityTable.svelte';

const row = (over: Record<string, unknown> = {}) => ({
	type: 'Case',
	record_type: 'case',
	is_case: true,
	regulator_id: 'HSE-1',
	date: '2025-03-12',
	organization: 'Acme Ltd',
	description: 'Failed to ensure safety',
	fine_amount: '£1,500',
	agency_link: 'https://example.org/case/1',
	...over
});

describe('RecentActivityTable', () => {
	it('shows each row with its date, fine and source link', () => {
		render(RecentActivityTable, {
			data: [
				row(),
				row({
					type: 'Notice',
					is_case: false,
					regulator_id: 'EA-1',
					agency_link: 'javascript:alert(1)'
				})
			]
		});

		const rows = within(screen.getByTestId('recent-activity')).getAllByRole('row');
		expect(rows).toHaveLength(3);
		expect(within(rows[1]).getByText('12 Mar 2025')).toBeInTheDocument();
		expect(within(rows[1]).getByText('£1,500')).toBeInTheDocument();
		expect(screen.getByText('Notice')).toBeInTheDocument();

		const links = screen.getAllByRole('link', { name: "Open on the regulator's site" });
		expect(links).toHaveLength(1);
		expect(links[0]).toHaveAttribute('href', 'https://example.org/case/1');
	});

	it('says so when there is nothing recent', () => {
		render(RecentActivityTable, { data: [] });
		expect(screen.getByText(/No recent activity/)).toBeInTheDocument();
	});
});
