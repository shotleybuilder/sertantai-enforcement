import { describe, expect, it, vi } from 'vitest';
import { isStaleChunk, reloadOnce } from './staleChunk';

// The errors kit's stale-chunk reload (hub#62): the three browsers' messages,
// and one full load per tab per 10 s.

function memory() {
	const m = new Map<string, string>();
	return {
		getItem: (k: string) => m.get(k) ?? null,
		setItem: (k: string, v: string) => void m.set(k, v)
	};
}

describe('isStaleChunk', () => {
	it('knows the three browsers’ messages, and nothing else', () => {
		for (const m of [
			'error loading dynamically imported module: https://sertantai.com/_app/immutable/nodes/30.abc.js',
			'Failed to fetch dynamically imported module: https://sif.sertantai.com/_app/x.js',
			'Importing a module script failed.'
		])
			expect(isStaleChunk(new TypeError(m))).toBe(true);
		expect(isStaleChunk('Failed to fetch dynamically imported module: /x.js')).toBe(true);
		expect(isStaleChunk(new Error('HTTP 500'))).toBe(false);
		expect(isStaleChunk(new TypeError('Failed to fetch'))).toBe(false);
		expect(isStaleChunk(undefined)).toBe(false);
	});
});

describe('reloadOnce', () => {
	it('loads the target page once, not again within 10 s, and again after', () => {
		const storage = memory();
		const go = vi.fn();
		expect(reloadOnce('/help', go, storage, 1_000)).toBe(true);
		expect(go).toHaveBeenCalledWith('/help');
		expect(reloadOnce('/help', go, storage, 5_000)).toBe(false);
		expect(reloadOnce('/help', go, storage, 12_000)).toBe(true);
		expect(go).toHaveBeenCalledTimes(2);
	});

	it('still reloads with no session storage, or one that throws', () => {
		const go = vi.fn();
		expect(reloadOnce('/a', go, null, 1_000)).toBe(true);
		const throwing = {
			getItem: () => {
				throw new Error('blocked');
			},
			setItem: () => {}
		};
		expect(reloadOnce('/b', go, throwing, 1_000)).toBe(true);
		expect(go).toHaveBeenCalledTimes(2);
	});
});
