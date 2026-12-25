// Master: sertantai-hub devkit/design/SertantaiFooter.test.ts (runs from each app's copy).
import { describe, it, expect } from 'vitest';
import { render, screen } from '@testing-library/svelte';
import SertantaiFooter from './SertantaiFooter.svelte';

describe('SertantaiFooter', () => {
	it('names Spongl Ltd with the current year', () => {
		render(SertantaiFooter);
		expect(screen.getByText(`© ${new Date().getFullYear()} Spongl Ltd`)).toBeTruthy();
	});

	it('renders the links it is given', () => {
		render(SertantaiFooter, {
			links: [
				{ href: '/about', label: 'About' },
				{ href: '/pricing', label: 'Pricing' }
			]
		});
		expect(screen.getByRole('link', { name: 'About' }).getAttribute('href')).toBe('/about');
		expect(screen.getByRole('link', { name: 'Pricing' }).getAttribute('href')).toBe('/pricing');
	});

	it('has no footer nav without links', () => {
		render(SertantaiFooter);
		expect(screen.queryByRole('navigation')).toBeNull();
	});

	it('keeps the page width by default, and drops it when wide', () => {
		const { container, unmount } = render(SertantaiFooter);
		expect(container.querySelector('footer > div')?.className).toContain('max-w-page');
		unmount();
		const wide = render(SertantaiFooter, { wide: true });
		expect(wide.container.querySelector('footer > div')?.className).not.toContain('max-w-');
	});
});
