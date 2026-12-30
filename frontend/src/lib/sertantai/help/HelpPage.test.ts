// Master: sertantai-hub devkit/help/HelpPage.test.ts (runs from each app's copy).
import { describe, it, expect } from 'vitest';
import { render, screen } from '@testing-library/svelte';
import { createRawSnippet } from 'svelte';
import HelpPage from './HelpPage.svelte';

const body = createRawSnippet(() => ({ render: () => '<div><h2>Steps</h2><p>Do the thing.</p></div>' }));

describe('HelpPage', () => {
	it('renders the title as the only h1, the body, and a back link to /help', () => {
		const { container } = render(HelpPage, {
			title: 'Invite someone',
			description: 'Add a person to your team',
			verified: '2026-12-14',
			children: body
		});
		const h1s = container.querySelectorAll('h1');
		expect(h1s).toHaveLength(1);
		expect(h1s[0].textContent?.trim()).toBe('Invite someone');
		expect(screen.getByRole('heading', { level: 2, name: 'Steps' })).toBeTruthy();
		expect(screen.getByRole('link', { name: '← Help' }).getAttribute('href')).toBe('/help');
		expect(container.querySelectorAll('main')).toHaveLength(1);
	});

	it('shows the date it was last checked', () => {
		render(HelpPage, { title: 'T', verified: '2026-12-14', children: body });
		expect(screen.getByText('Last checked 2026-12-14')).toBeTruthy();
	});

	it('shows a YAML date (a Date object) as the day only', () => {
		render(HelpPage, { title: 'T', verified: new Date('2026-12-14'), children: body });
		expect(screen.getByText('Last checked 2026-12-14')).toBeTruthy();
	});

	it('has no back link on the index, and no date line without one', () => {
		render(HelpPage, { title: 'Help', index: true, children: body });
		expect(screen.queryByRole('link', { name: '← Help' })).toBeNull();
		expect(screen.queryByText(/Last checked/)).toBeNull();
	});
});
