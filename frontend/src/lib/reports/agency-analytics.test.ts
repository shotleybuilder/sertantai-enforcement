import { describe, it, expect } from 'vitest';
import { agencyStats, agencyCsv } from './agency-analytics';

const agencies = [
	{ id: 'a1', name: 'Health and Safety Executive' },
	{ id: 'a2', name: 'Environment Agency' },
	{ id: 'a3', name: 'Gambling Commission' }
];

const cases = [
	{ agency_id: 'a1', offence_fine: '2000.00' },
	{ agency_id: 'a1', offence_fine: '1000.00' },
	{ agency_id: 'a2', offence_fine: 500 },
	{ agency_id: 'a2', offence_fine: null },
	{ agency_id: 'gone', offence_fine: '99.00' }
];

describe('agencyStats', () => {
	it('counts cases and sums fines as numbers per agency', () => {
		const [hse, ea] = agencyStats(
			agencies,
			cases,
			new Map([
				['a1', 10],
				['a2', 1]
			])
		);

		expect(hse).toMatchObject({
			id: 'a1',
			name: 'Health and Safety Executive',
			cases: 2,
			totalFines: 3000,
			avgFine: 1500,
			notices: 10
		});
		expect(ea).toMatchObject({ cases: 2, totalFines: 500, avgFine: 250, notices: 1 });
	});

	it('gives each agency its share of all the cases', () => {
		const [hse, ea, gc] = agencyStats(agencies, cases, new Map());

		expect(hse.caseShare).toBeCloseTo(40);
		expect(ea.caseShare).toBeCloseTo(40);
		expect(gc.caseShare).toBe(0);
	});

	it('leaves notices null while a count is unknown', () => {
		const stats = agencyStats(agencies, cases, new Map([['a1', 3]]));

		expect(stats.find((s) => s.id === 'a2')?.notices).toBeNull();
	});

	it('sorts by cases plus notices, with idle agencies last', () => {
		const stats = agencyStats(agencies, cases, new Map([['a2', 5]]));

		expect(stats.map((s) => s.id)).toEqual(['a2', 'a1', 'a3']);
		expect(stats[2]).toMatchObject({ cases: 0, totalFines: 0, avgFine: 0 });
	});
});

describe('agencyCsv', () => {
	it('has a header and one row per agency, with a blank for an unknown count', () => {
		const csv = agencyCsv(agencyStats(agencies, cases, new Map([['a1', 10]])), '2026-12-26');
		const lines = csv.split('\n');

		expect(lines[0]).toBe('# Agency Performance Report - 2026-12-26');
		expect(lines[2]).toBe('Regulator,Cases,Total Fines,Average Fine,Notices,Share of Cases %');
		expect(lines[3]).toBe('"Health and Safety Executive",2,3000.00,1500.00,10,40.0');
		expect(lines[4]).toBe('"Environment Agency",2,500.00,250.00,,40.0');
		expect(lines).toHaveLength(6);
	});
});
