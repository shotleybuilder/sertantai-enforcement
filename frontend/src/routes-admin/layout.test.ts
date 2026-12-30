import { describe, it, expect, vi, beforeEach } from 'vitest';
import { render, screen, fireEvent, within } from '@testing-library/svelte';
import { createRawSnippet } from 'svelte';

// The admin root layout under the design kit's header (#52 part 2): Overview is
// back in the nav, lit only where no longer link matches, and the Apps menu
// leads back to the hub.
const state = vi.hoisted(() => ({ path: '/admin' }));

vi.mock('$app/state', () => ({
	page: {
		get url() {
			return new URL(`http://localhost${state.path}`);
		}
	}
}));
vi.mock('$lib/query/client', () => ({ queryClient: null }));

import Layout from './+layout.svelte';

const children = createRawSnippet(() => ({ render: () => '<p>page</p>' }));
const main = () => screen.getByRole('navigation', { name: 'Main' });
const lit = () =>
	within(main())
		.queryAllByRole('link')
		.filter((a) => a.getAttribute('aria-current') === 'page')
		.map((a) => a.textContent?.trim());

describe('admin layout', () => {
	beforeEach(() => {
		state.path = '/admin';
	});

	it('on the overview, Overview is the one lit link', () => {
		render(Layout, { children });
		expect(lit()).toEqual(['Overview']);
	});

	it('on Releases, Releases is lit and Overview is not', () => {
		state.path = '/admin/releases';
		render(Layout, { children });
		expect(lit()).toEqual(['Releases']);
	});

	it('the Apps menu leads back to the hub', async () => {
		render(Layout, { children });
		await fireEvent.click(within(main()).getByRole('button', { name: 'Apps' }));
		const hub = screen.getAllByRole('link', { name: 'Hub' })[0];
		expect(hub.getAttribute('href')).toMatch(/\/dashboard$/);
	});
});
