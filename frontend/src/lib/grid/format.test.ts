import { describe, expect, it } from 'vitest';
import { formatDate, formatMoney, truncate } from './format';

describe('grid formats', () => {
	it('formats dates, money and long text, with a dash for nothing', () => {
		expect(formatDate('2025-03-12')).toBe('12 Mar 2025');
		expect(formatDate(null)).toBe('—');
		expect(formatMoney(1500)).toBe('£1,500.00');
		expect(formatMoney('20000.5')).toBe('£20,000.50');
		expect(formatMoney(null)).toBe('—');
		expect(truncate(5)('abcdefgh')).toBe('abcde…');
		expect(truncate(5)('abc')).toBe('abc');
	});
});
