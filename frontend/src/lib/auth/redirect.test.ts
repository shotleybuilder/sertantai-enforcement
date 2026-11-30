import { describe, it, expect } from 'vitest';
import { safeDest, DEFAULT_DEST } from './redirect';

describe('safeDest (no open redirect)', () => {
	it('keeps a same-site path', () => {
		expect(safeDest('/notices?agency=hse')).toBe('/notices?agency=hse');
	});

	it.each([
		[null],
		[undefined],
		[''],
		['https://evil.example/'],
		['//evil.example'],
		['/\\evil.example'],
		['javascript:alert(1)'],
		['cases']
	])('falls back for %s', (dest) => {
		expect(safeDest(dest)).toBe(DEFAULT_DEST);
	});
});
