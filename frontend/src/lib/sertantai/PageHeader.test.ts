// Master: sertantai-hub devkit/design/PageHeader.test.ts (runs from each app's copy).
import { describe, it, expect } from 'vitest';
import { render, screen } from '@testing-library/svelte';
import { createRawSnippet } from 'svelte';
import PageHeader from './PageHeader.svelte';

describe('PageHeader', () => {
	it('renders the title as the only h1, with no back link by default', () => {
		const { container } = render(PageHeader, { title: 'Users' });
		const h1s = container.querySelectorAll('h1');
		expect(h1s).toHaveLength(1);
		expect(h1s[0].textContent?.trim()).toBe('Users');
		expect(screen.queryByRole('link')).toBeNull();
	});

	it('shows the count, subtitle and back link', () => {
		render(PageHeader, {
			title: 'Users',
			count: 12,
			subtitle: 'Everyone in your organisation',
			back: { href: '/dashboard', label: 'Dashboard' }
		});
		expect(screen.getByRole('heading', { level: 1 }).textContent).toContain('12');
		expect(screen.getByText('Everyone in your organisation')).toBeTruthy();
		const back = screen.getByRole('link', { name: '← Dashboard' });
		expect(back.getAttribute('href')).toBe('/dashboard');
	});

	it('renders the actions and children', () => {
		const actions = createRawSnippet(() => ({ render: () => '<button>Invite</button>' }));
		const children = createRawSnippet(() => ({ render: () => '<nav>Tabs</nav>' }));
		render(PageHeader, { title: 'Admin', actions, children });
		expect(screen.getByRole('button', { name: 'Invite' })).toBeTruthy();
		expect(screen.getByText('Tabs')).toBeTruthy();
	});
});
