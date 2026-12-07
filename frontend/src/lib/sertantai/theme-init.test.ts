// Master: sertantai-hub devkit/design/theme-init.test.ts (runs from each app's copy).
// Runs the static script's own source, as the browser would before the page paints.
import { describe, it, expect, afterEach, vi } from 'vitest';
import source from './theme-init.js?raw';

// The source is the kit's own static file (a ?raw import at build time), never
// user input: running it this way is how the browser runs it, as a script.
const run = () => new Function(source)();

afterEach(() => {
	vi.restoreAllMocks();
	localStorage.clear();
	document.documentElement.removeAttribute('data-theme');
});

describe('theme-init.js', () => {
	it.each(['light', 'dark'])('applies a stored %s', (value) => {
		localStorage.setItem('sertantai-theme', value);
		run();
		expect(document.documentElement.getAttribute('data-theme')).toBe(value);
	});

	it('sets nothing when nothing is stored', () => {
		run();
		expect(document.documentElement.hasAttribute('data-theme')).toBe(false);
	});

	it('ignores an unknown value', () => {
		localStorage.setItem('sertantai-theme', 'dark; background:red');
		run();
		expect(document.documentElement.hasAttribute('data-theme')).toBe(false);
	});

	it('does not throw when storage is blocked', () => {
		vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
			throw new Error('blocked');
		});
		expect(run).not.toThrow();
		expect(document.documentElement.hasAttribute('data-theme')).toBe(false);
	});
});
