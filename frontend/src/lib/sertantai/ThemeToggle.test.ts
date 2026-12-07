// Master: sertantai-hub devkit/design/ThemeToggle.test.ts (runs from each app's copy).
import { describe, it, expect, afterEach } from 'vitest';
import { render, screen, fireEvent } from '@testing-library/svelte';
import ThemeToggle from './ThemeToggle.svelte';
import { THEME_KEY } from './theme';

afterEach(() => {
	localStorage.clear();
	document.documentElement.removeAttribute('data-theme');
});

const pressed = (name: string) =>
	screen.getByRole('button', { name }).getAttribute('aria-pressed') === 'true';

describe('ThemeToggle', () => {
	it('offers system, light and dark, with system chosen by default', () => {
		render(ThemeToggle);
		expect(screen.getAllByRole('button')).toHaveLength(3);
		expect(pressed('System theme')).toBe(true);
		expect(pressed('Light theme')).toBe(false);
		expect(pressed('Dark theme')).toBe(false);
	});

	it('applies, stores and marks a choice', async () => {
		render(ThemeToggle);
		await fireEvent.click(screen.getByRole('button', { name: 'Dark theme' }));
		expect(document.documentElement.getAttribute('data-theme')).toBe('dark');
		expect(localStorage.getItem(THEME_KEY)).toBe('dark');
		expect(pressed('Dark theme')).toBe(true);
		expect(pressed('System theme')).toBe(false);
	});

	it('shows the stored choice on mount', async () => {
		localStorage.setItem(THEME_KEY, 'light');
		render(ThemeToggle);
		await Promise.resolve();
		expect(pressed('Light theme')).toBe(true);
	});
});
