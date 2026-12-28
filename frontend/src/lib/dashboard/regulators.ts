/**
 * The dashboard's "By regulator" rows and totals, from the metrics'
 * `agency_stats` (session 2026-12-28-tenant-dashboard-agencies). The all-time
 * keys (`all_case_count` …) came with that session; a metrics row computed
 * before it has only the period's counts, which are used instead.
 */
import type { DashboardStats } from '$lib/query/dashboard';

export type AgencyStat = DashboardStats['agency_stats'][number];

export interface RegulatorRow {
	code: string;
	name: string;
	cases: number;
	notices: number;
	fines: number;
	latestCase: string | null;
	latestNotice: string | null;
}

export interface Totals {
	cases: number;
	notices: number;
	fines: number;
	regulators: number;
}

const num = (value: unknown): number => {
	const n = typeof value === 'number' ? value : parseFloat(String(value ?? '0'));
	return Number.isFinite(n) ? n : 0;
};

/** One row per regulator with any records, the most records first. */
export function regulatorRows(stats: AgencyStat[]): RegulatorRow[] {
	return stats
		.map((s) => ({
			code: String(s.agency_code ?? ''),
			name: s.agency_name,
			cases: num(s.all_case_count ?? s.case_count),
			notices: num(s.all_notice_count ?? s.notice_count),
			fines: num(s.all_total_fines ?? s.total_fines),
			latestCase: s.latest_case_date ?? null,
			latestNotice: s.latest_notice_date ?? null
		}))
		.filter((r) => r.code && r.cases + r.notices > 0)
		.sort((a, b) => b.cases + b.notices - (a.cases + a.notices));
}

/** The top row: all-time totals; regulators are those with any records. */
export function totals(rows: RegulatorRow[]): Totals {
	return {
		cases: rows.reduce((sum, r) => sum + r.cases, 0),
		notices: rows.reduce((sum, r) => sum + r.notices, 0),
		fines: rows.reduce((sum, r) => sum + r.fines, 0),
		regulators: rows.length
	};
}
