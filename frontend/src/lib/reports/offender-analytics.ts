/**
 * Offender analytics for the /reports/offenders page.
 *
 * Ported from the retired Phoenix LiveView `EhsEnforcementWeb.ReportsLive.Offenders`
 * (session 2026-11-28-retire-legacy-liveviews). Pure functions over the offenders
 * synced by ElectricSQL, so the page needs no API call.
 */
import type { Offender } from '$lib/db/schema';

/** The offender fields the analytics read. */
export type OffenderFigures = Pick<
	Offender,
	'name' | 'industry' | 'total_fines' | 'total_cases' | 'total_notices'
>;

export interface IndustryStat {
	industry: string;
	count: number;
	totalFines: number;
	avgFines: number;
}

/** An offender with more than this many cases plus notices is a repeat offender. */
export const REPEAT_THRESHOLD = 2;

/** Electric can deliver numeric columns as strings; null and junk count as 0. */
function toNumber(value: unknown): number {
	const n = typeof value === 'number' ? value : Number(value);
	return Number.isFinite(n) ? n : 0;
}

/**
 * Offender count, total fines and average fines per industry ("Unknown" when unset),
 * largest total fines first.
 */
export function industryStats(offenders: OffenderFigures[]): IndustryStat[] {
	const groups = new Map<string, { count: number; totalFines: number }>();

	for (const offender of offenders) {
		const industry = offender.industry?.trim() || 'Unknown';
		const group = groups.get(industry) ?? { count: 0, totalFines: 0 };
		group.count += 1;
		group.totalFines += toNumber(offender.total_fines);
		groups.set(industry, group);
	}

	return [...groups.entries()]
		.map(([industry, { count, totalFines }]) => ({
			industry,
			count,
			totalFines,
			avgFines: totalFines / count
		}))
		.sort((a, b) => b.totalFines - a.totalFines || a.industry.localeCompare(b.industry));
}

/** The `limit` offenders with the largest total fines. */
export function topOffenders<T extends OffenderFigures>(offenders: T[], limit = 10): T[] {
	return [...offenders]
		.sort((a, b) => toNumber(b.total_fines) - toNumber(a.total_fines))
		.slice(0, limit);
}

/** Whether an offender has more than REPEAT_THRESHOLD cases plus notices. */
export function isRepeatOffender(offender: OffenderFigures): boolean {
	return toNumber(offender.total_cases) + toNumber(offender.total_notices) > REPEAT_THRESHOLD;
}

/** The share of offenders who are repeat offenders, as a rounded percentage. */
export function repeatOffenderPercentage(offenders: OffenderFigures[]): number {
	if (offenders.length === 0) return 0;
	const repeats = offenders.filter(isRepeatOffender).length;
	return Math.round((repeats / offenders.length) * 100);
}

/** A CSV field, quoted, with embedded quotes doubled. */
function csvText(value: string | null | undefined): string {
	return `"${(value ?? '').replace(/"/g, '""')}"`;
}

/**
 * The analytics as CSV, with the same sections and headers as the LiveView's export.
 */
export function analyticsCsv(
	offenders: OffenderFigures[],
	today: string = new Date().toISOString().slice(0, 10)
): string {
	const industryRows = industryStats(offenders).map(
		(s) => `${csvText(s.industry)},${s.count},${s.totalFines.toFixed(2)},${s.avgFines.toFixed(2)}`
	);

	const topRows = topOffenders(offenders).map(
		(o) =>
			`${csvText(o.name)},${toNumber(o.total_fines).toFixed(2)},${toNumber(o.total_cases)},${toNumber(o.total_notices)},${csvText(o.industry)}`
	);

	return [
		`# Offender Analytics Report - ${today}`,
		'',
		'## Industry Analysis',
		'Industry,Offender Count,Total Fines,Average Fines',
		...industryRows,
		'',
		'## Top Offenders',
		'Top Offender Name,Total Fines,Total Cases,Total Notices,Industry',
		...topRows,
		'',
		'## Summary Statistics',
		`Repeat Offender Percentage,${repeatOffenderPercentage(offenders)}%`
	].join('\n');
}
