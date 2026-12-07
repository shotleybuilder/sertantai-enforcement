// Sertantai design kit: the theme choice (system, light or dark), kept per browser.
// Master: sertantai-hub devkit/design/theme.ts. theme-init.js applies the stored
// value before the page paints; this module reads and changes it afterwards.

export type Theme = 'system' | 'light' | 'dark';

export const THEME_KEY = 'sertantai-theme';

/** The stored choice; `system` when none, when the value is unknown, or when storage is blocked. */
export function getTheme(): Theme {
	try {
		const value = window.localStorage.getItem(THEME_KEY);
		return value === 'light' || value === 'dark' ? value : 'system';
	} catch {
		return 'system';
	}
}

/** Apply a choice to <html data-theme> and remember it; `system` clears both. */
export function setTheme(theme: Theme): void {
	const root = document.documentElement;
	if (theme === 'system') root.removeAttribute('data-theme');
	else root.setAttribute('data-theme', theme);
	try {
		if (theme === 'system') window.localStorage.removeItem(THEME_KEY);
		else window.localStorage.setItem(THEME_KEY, theme);
	} catch {
		// Storage blocked: the choice holds for this page only.
	}
}
