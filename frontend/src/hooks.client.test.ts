import { describe, it, expect, vi, beforeEach } from 'vitest';

// handleError (hub#62): a stale chunk reloads once and isn't reported; any
// other error, or a stale chunk already reloaded, is reported.
const h = vi.hoisted(() => ({ capture: vi.fn(), reload: vi.fn() }));

vi.mock('$lib/errorTracking', () => ({ captureError: h.capture, initErrorTracking: vi.fn() }));
vi.mock('$lib/errorTracking/staleChunk', async (orig) => ({
	...(await orig<typeof import('$lib/errorTracking/staleChunk')>()),
	reloadOnce: h.reload
}));

import { handleError } from './hooks.client';

const STALE = new TypeError(
	'error loading dynamically imported module: https://sertantai.com/enforcement/_app/immutable/nodes/30.x.js'
);
const call = (error: unknown) =>
	handleError({
		error,
		event: { url: new URL('https://sertantai.com/enforcement/cases') },
		status: 500,
		message: 'Internal Error'
	} as unknown as Parameters<typeof handleError>[0]);

beforeEach(() => {
	h.capture.mockReset();
	h.reload.mockReset();
});

describe('hooks.client handleError', () => {
	it('a stale chunk reloads the target page and is not reported', () => {
		h.reload.mockReturnValue(true);
		call(STALE);
		expect(h.reload).toHaveBeenCalledWith('https://sertantai.com/enforcement/cases');
		expect(h.capture).not.toHaveBeenCalled();
	});

	it('a stale chunk already reloaded in this tab is reported', () => {
		h.reload.mockReturnValue(false);
		call(STALE);
		expect(h.capture).toHaveBeenCalledWith(STALE);
	});

	it('any other error is reported, with no reload', () => {
		const err = new Error('HTTP 500');
		call(err);
		expect(h.reload).not.toHaveBeenCalled();
		expect(h.capture).toHaveBeenCalledWith(err);
	});
});
