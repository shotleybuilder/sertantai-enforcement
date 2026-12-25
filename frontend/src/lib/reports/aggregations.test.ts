import { describe, it, expect } from 'vitest';
import {
	calculateStats,
	groupByAndSum,
	bucketByRange,
	topByFine,
	countByAgency
} from './aggregations';

// The API sends money as Ash's decimal strings ("2000.00"), not numbers (#49).
type Row = { id: string; offender_id: string; agency_id: string; offence_fine: string | null };
const row = (id: string, offender: string, agency: string, fine: string | null): Row => ({
	id,
	offender_id: offender,
	agency_id: agency,
	offence_fine: fine
});

const cases = [
	row('c1', 'o1', 'a1', '2000.00'),
	row('c2', 'o1', 'a1', '500.50'),
	row('c3', 'o2', 'a2', '10000.00'),
	row('c4', 'o3', 'a1', null)
];

describe('money as decimal strings', () => {
	it('calculateStats sums them as numbers', () => {
		const stats = calculateStats(cases, 'offence_fine');
		expect(stats.count).toBe(3);
		expect(stats.sum).toBeCloseTo(12500.5);
		expect(stats.max).toBe(10000);
	});

	it('groupByAndSum sums them as numbers', () => {
		const o1 = groupByAndSum(cases, 'offender_id', 'offence_fine').find((g) => g.name === 'o1');
		expect(o1?.value).toBeCloseTo(2500.5);
	});

	it('bucketByRange buckets them by value', () => {
		const buckets = bucketByRange(cases, 'offence_fine', [
			{ min: 0, max: 5000, label: 'low' },
			{ min: 5000, max: Infinity, label: 'high' }
		]);
		expect(buckets.map((b) => b.count)).toEqual([3, 1]);
	});
});

describe('topByFine', () => {
	it('groups by offender id and names the bars, highest first', () => {
		const names = new Map([
			['o1', 'Acme Ltd'],
			['o2', 'Widget plc']
		]);
		expect(topByFine(cases, names)).toEqual([
			{ name: 'Widget plc', value: 10000 },
			{ name: 'Acme Ltd', value: 2500.5 },
			{ name: 'Unknown', value: 0 }
		]);
	});

	it('keeps the top 10 and shortens long names', () => {
		const many = Array.from({ length: 12 }, (_, i) => row(`c${i}`, `o${i}`, 'a1', `${i + 1}.00`));
		const long = new Map([['o11', 'A'.repeat(50)]]);
		const top = topByFine(many, long);
		expect(top).toHaveLength(10);
		expect(top[0]).toEqual({ name: 'A'.repeat(40) + '...', value: 12 });
	});
});

describe('countByAgency', () => {
	it('counts by agency id, named from the agencies', () => {
		const names = new Map([
			['a1', 'Health and Safety Executive'],
			['a2', 'Environment Agency']
		]);
		expect(countByAgency(cases, names)).toEqual([
			{ name: 'Health and Safety Executive', value: 3 },
			{ name: 'Environment Agency', value: 1 }
		]);
	});
});
