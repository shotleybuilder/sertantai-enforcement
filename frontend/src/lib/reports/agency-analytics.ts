/**
 * Agency Performance figures (`/reports/agencies`): cases, fines and notices
 * per regulator, from the cases table and one notice count per agency.
 */
import { toNumber } from './aggregations';

export interface AgencyRef {
	id: string;
	name: string;
}

export interface AgencyCaseFigures {
	agency_id: string;
	offence_fine: unknown;
}

export interface AgencyStat {
	id: string;
	name: string;
	cases: number;
	totalFines: number;
	avgFine: number;
	/** null while the count is unknown or its request failed */
	notices: number | null;
	/** this agency's percentage of all the cases */
	caseShare: number;
}

/** One row per agency, busiest first (cases plus notices), idle agencies last. */
export function agencyStats(
	agencies: AgencyRef[],
	cases: AgencyCaseFigures[],
	noticeCounts: Map<string, number>
): AgencyStat[] {
	const byAgency = new Map<string, { cases: number; fines: number }>();
	for (const c of cases) {
		const entry = byAgency.get(c.agency_id) ?? { cases: 0, fines: 0 };
		entry.cases += 1;
		entry.fines += toNumber(c.offence_fine);
		byAgency.set(c.agency_id, entry);
	}

	const totalCases = cases.length;

	return agencies
		.map((agency) => {
			const figures = byAgency.get(agency.id) ?? { cases: 0, fines: 0 };
			return {
				id: agency.id,
				name: agency.name,
				cases: figures.cases,
				totalFines: figures.fines,
				avgFine: figures.cases > 0 ? figures.fines / figures.cases : 0,
				notices: noticeCounts.get(agency.id) ?? null,
				caseShare: totalCases > 0 ? (figures.cases / totalCases) * 100 : 0
			};
		})
		.sort(
			(a, b) =>
				b.cases + (b.notices ?? 0) - (a.cases + (a.notices ?? 0)) || a.name.localeCompare(b.name)
		);
}

function csvText(value: string): string {
	return `"${value.replace(/"/g, '""')}"`;
}

/** The figures as CSV; an unknown notice count is left blank. */
export function agencyCsv(
	stats: AgencyStat[],
	today: string = new Date().toISOString().slice(0, 10)
): string {
	return [
		`# Agency Performance Report - ${today}`,
		'',
		'Regulator,Cases,Total Fines,Average Fine,Notices,Share of Cases %',
		...stats.map(
			(s) =>
				`${csvText(s.name)},${s.cases},${s.totalFines.toFixed(2)},${s.avgFine.toFixed(2)},${s.notices ?? ''},${s.caseShare.toFixed(1)}`
		)
	].join('\n');
}
