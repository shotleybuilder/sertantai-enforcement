// Master: sertantai-hub devkit/design/theme.test.ts (runs from each app's copy).
import { describe, it, expect, afterEach, vi } from 'vitest';
import { getTheme, setTheme, THEME_KEY } from './theme';

afterEach(() => {
	vi.restoreAllMocks();
	localStorage.clear();
	document.documentElement.removeAttribute('data-theme');
});

function blockStorage() {
	vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
		throw new Error('blocked');
	});
	vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
		throw new Error('blocked');
	});
	vi.spyOn(Storage.prototype, 'removeItem').mockImplementation(() => {
		throw new Error('blocked');
	});
}

describe('getTheme', () => {
	it('is system when nothing is stored', () => {
		expect(getTheme()).toBe('system');
	});

	it.each(['light', 'dark'] as const)('returns a stored %s', (value) => {
		localStorage.setItem(THEME_KEY, value);
		expect(getTheme()).toBe(value);
	});

	it('treats an unknown value as system', () => {
		localStorage.setItem(THEME_KEY, 'sepia');
		expect(getTheme()).toBe('system');
	});

	it('is system when storage is blocked', () => {
		blockStorage();
		expect(getTheme()).toBe('system');
	});
});

describe('setTheme', () => {
	it('stores dark and sets data-theme', () => {
		setTheme('dark');
		expect(localStorage.getItem(THEME_KEY)).toBe('dark');
		expect(document.documentElement.getAttribute('data-theme')).toBe('dark');
	});

	it('clears both for system', () => {
		setTheme('light');
		setTheme('system');
		expect(localStorage.getItem(THEME_KEY)).toBeNull();
		expect(document.documentElement.hasAttribute('data-theme')).toBe(false);
	});

	it('still applies the theme when storage is blocked', () => {
		blockStorage();
		expect(() => setTheme('dark')).not.toThrow();
		expect(document.documentElement.getAttribute('data-theme')).toBe('dark');
	});
});
