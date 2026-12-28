import { describe, it, expect } from 'vitest';
import { regulatorRows, totals, type AgencyStat } from './regulators';

const stat = (over: Partial<AgencyStat>): AgencyStat => ({
	agency_id: 'a',
	agency_code: 'hse',
	agency_name: 'Health and Safety Executive',
	case_count: 0,
	notice_count: 0,
	...over
});

describe('regulatorRows', () => {
	it('uses the all-time figures, drops regulators with no records, most records first', () => {
		const rows = regulatorRows([
			stat({ agency_code: 'ea', agency_name: 'EA', all_case_count: 5, all_notice_count: 1 }),
			stat({
				agency_code: 'hse',
				all_case_count: 100,
				all_notice_count: 400,
				all_total_fines: '2500.50',
				latest_case_date: '2025-10-20',
				latest_notice_date: '2026-11-07'
			}),
			stat({ agency_code: 'onr', agency_name: 'ONR', all_case_count: 0, all_notice_count: 0 })
		]);
		expect(rows.map((r) => r.code)).toEqual(['hse', 'ea']);
		expect(rows[0]).toMatchObject({
			cases: 100,
			notices: 400,
			fines: 2500.5,
			latestCase: '2025-10-20',
			latestNotice: '2026-11-07'
		});
	});

	it('falls back to the period counts for a metrics row computed before the all-time keys', () => {
		const [row] = regulatorRows([stat({ case_count: 3, notice_count: 2, total_fines: 10 })]);
		expect(row).toMatchObject({ cases: 3, notices: 2, fines: 10, latestCase: null });
	});
});

describe('totals', () => {
	it('sums the rows', () => {
		const rows = regulatorRows([
			stat({ agency_code: 'hse', all_case_count: 2, all_notice_count: 3, all_total_fines: 100 }),
			stat({ agency_code: 'ea', all_case_count: 1, all_notice_count: 0, all_total_fines: '50' })
		]);
		expect(totals(rows)).toEqual({ cases: 3, notices: 3, fines: 150, regulators: 2 });
	});
});
