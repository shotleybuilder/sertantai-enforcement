import { describe, it, expect } from 'vitest';
import {
	industryStats,
	topOffenders,
	isRepeatOffender,
	repeatOffenderPercentage,
	analyticsCsv,
	type OffenderFigures
} from './offender-analytics';

function offender(overrides: Partial<OffenderFigures> = {}): OffenderFigures {
	return {
		name: 'Acme Ltd',
		industry: 'Construction',
		total_fines: 0,
		total_cases: 0,
		total_notices: 0,
		...overrides
	};
}

describe('industryStats', () => {
	it('groups by industry with count, total and average fines, largest total first', () => {
		const stats = industryStats([
			offender({ industry: 'Construction', total_fines: 1000 }),
			offender({ industry: 'Construction', total_fines: 3000 }),
			offender({ industry: 'Manufacturing', total_fines: 10000 })
		]);

		expect(stats).toEqual([
			{ industry: 'Manufacturing', count: 1, totalFines: 10000, avgFines: 10000 },
			{ industry: 'Construction', count: 2, totalFines: 4000, avgFines: 2000 }
		]);
	});

	it('puts a null or blank industry under Unknown', () => {
		const stats = industryStats([offender({ industry: null }), offender({ industry: '  ' })]);
		expect(stats).toEqual([{ industry: 'Unknown', count: 2, totalFines: 0, avgFines: 0 }]);
	});

	it('reads numeric strings from Electric and treats junk as 0', () => {
		const stats = industryStats([
			offender({ total_fines: '2500.50' as unknown as number }),
			offender({ total_fines: null as unknown as number })
		]);
		expect(stats[0].totalFines).toBeCloseTo(2500.5);
	});

	it('returns an empty list for no offenders', () => {
		expect(industryStats([])).toEqual([]);
	});
});

describe('topOffenders', () => {
	it('returns the largest total fines first, up to the limit', () => {
		const list = [10, 50, 30, 20].map((fines, i) =>
			offender({ name: `O${i}`, total_fines: fines })
		);
		expect(topOffenders(list, 2).map((o) => o.name)).toEqual(['O1', 'O2']);
	});

	it('does not reorder its input', () => {
		const list = [offender({ name: 'A', total_fines: 1 }), offender({ name: 'B', total_fines: 2 })];
		topOffenders(list);
		expect(list.map((o) => o.name)).toEqual(['A', 'B']);
	});
});

describe('repeat offenders', () => {
	it('counts more than 2 cases plus notices as a repeat', () => {
		expect(isRepeatOffender(offender({ total_cases: 1, total_notices: 1 }))).toBe(false);
		expect(isRepeatOffender(offender({ total_cases: 2, total_notices: 1 }))).toBe(true);
	});

	it('gives the rounded percentage of repeat offenders', () => {
		const list = [
			offender({ total_cases: 3 }),
			offender({ total_notices: 5 }),
			offender({ total_cases: 1 })
		];
		expect(repeatOffenderPercentage(list)).toBe(67);
	});

	it('is 0 for no offenders', () => {
		expect(repeatOffenderPercentage([])).toBe(0);
	});
});

describe('analyticsCsv', () => {
	it('has the industry, top offender and summary sections', () => {
		const csv = analyticsCsv(
			[
				offender({ name: 'Big "Fine" Co', total_fines: 5000, total_cases: 3 }),
				offender({ name: 'Small Co', industry: null, total_fines: 100 })
			],
			'2026-11-28'
		);
		const lines = csv.split('\n');

		expect(lines[0]).toBe('# Offender Analytics Report - 2026-11-28');
		expect(lines).toContain('Industry,Offender Count,Total Fines,Average Fines');
		expect(lines).toContain('"Construction",1,5000.00,5000.00');
		expect(lines).toContain('"Unknown",1,100.00,100.00');
		expect(lines).toContain('"Big ""Fine"" Co",5000.00,3,0,"Construction"');
		expect(lines[lines.length - 1]).toBe('Repeat Offender Percentage,50%');
	});
});
