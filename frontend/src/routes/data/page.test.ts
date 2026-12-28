/**
 * The retired Data page (session 2026-12-28, gridlite for the other tables,
 * pass rule 3): it sends old links on to Cases.
 */
import { describe, it, expect, vi } from 'vitest';
import { render, screen } from '@testing-library/svelte';

const goto = vi.hoisted(() => vi.fn());
vi.mock('$app/navigation', () => ({ goto }));

import DataPage from './+page.svelte';

describe('Data page (retired)', () => {
	it('redirects to /cases, replacing the history entry', () => {
		render(DataPage);
		expect(goto).toHaveBeenCalledWith('/cases', { replaceState: true });
	});

	it('links to Cases and Notices while it goes', () => {
		render(DataPage);
		expect(screen.getByRole('link', { name: 'Cases' })).toHaveAttribute('href', '/cases');
		expect(screen.getByRole('link', { name: 'Notices' })).toHaveAttribute('href', '/notices');
	});
});
