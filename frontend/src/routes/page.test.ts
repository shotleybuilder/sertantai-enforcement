import { describe, it, expect, vi, afterEach } from 'vitest';
import { render, screen } from '@testing-library/svelte';
import Page from './+page.svelte';

// The homepage is a static, prerendered entry page (the stats dashboard and the
// natural-language search were retired in split step 7, #15). It links into the
// data, which needs a hub sign-in, and calls no API itself.
describe('Landing page (+page.svelte)', () => {
	afterEach(() => {
		vi.restoreAllMocks();
	});

	it('renders the heading', () => {
		render(Page);
		expect(screen.getByRole('heading', { level: 1, name: 'Sertantai Enforcement' })).toBeTruthy();
	});

	it('links to each entry point', () => {
		render(Page);
		const hrefs = screen.getAllByRole('link').map((a) => a.getAttribute('href'));
		for (const href of ['/cases', '/notices', '/offenders', '/legislation']) {
			expect(hrefs).toContain(href);
		}
	});

	it('makes no API call', () => {
		const fetchSpy = vi.spyOn(globalThis, 'fetch');
		render(Page);
		expect(fetchSpy).not.toHaveBeenCalled();
	});

	it('has no admin login link (the local login was retired in split step 4b)', () => {
		render(Page);
		const hrefs = screen.getAllByRole('link').map((a) => a.getAttribute('href') ?? '');
		expect(hrefs.some((h) => h.includes('/admin') || h.includes('/login'))).toBe(false);
	});
});
