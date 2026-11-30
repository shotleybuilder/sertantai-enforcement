import { describe, it, expect } from 'vitest';
import { safeDest, DEFAULT_DEST } from './redirect';

const ORIGIN = 'https://enforcement.sertantai.com';

describe('safeDest (no open redirect)', () => {
	it('keeps a same-origin path, its query and hash', () => {
		expect(safeDest('/notices?agency=hse#top', ORIGIN)).toBe('/notices?agency=hse#top');
	});

	it.each([
		[null],
		[undefined],
		[''],
		['https://evil.example/'],
		['//evil.example'],
		['/\\evil.example'],
		['/\t/evil.example'],
		['/\n/evil.example'],
		['/\r/evil.example'],
		['/\\/evil.example'],
		['\t//evil.example'],
		['javascript:alert(1)'],
		['cases']
	])('falls back for %j', (dest) => {
		expect(safeDest(dest, ORIGIN)).toBe(DEFAULT_DEST);
	});

	it('defaults to the page origin', () => {
		expect(safeDest('/offenders')).toBe('/offenders');
		expect(safeDest('/\t/evil.example')).toBe(DEFAULT_DEST);
	});
});
