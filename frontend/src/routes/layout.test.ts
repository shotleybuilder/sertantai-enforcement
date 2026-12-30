import { describe, it, expect, vi, beforeEach } from 'vitest';
import { render, screen, fireEvent, within } from '@testing-library/svelte';
import { createRawSnippet, tick } from 'svelte';

// The root layout feeds the design kit's header from the session claims
// (session 2026-12-07-design-kit; as the hub's layout.test.ts): the links only
// when signed in, the user, Sign Out (C15) and Sign In to the hub.
const mocks = vi.hoisted(() => ({
	loadSession: vi.fn(async () => null),
	signOut: vi.fn(async () => {}),
	redirectToLogin: vi.fn()
}));

vi.mock('$app/state', () => ({ page: { url: new URL('http://localhost/cases') } }));
vi.mock('$lib/query/client', () => ({ queryClient: null }));
vi.mock('$lib/auth/signout', () => ({ signOut: mocks.signOut }));
vi.mock('$lib/auth/refresh', () => ({ redirectToLogin: mocks.redirectToLogin }));
vi.mock('$lib/stores/auth', async () => {
	const { writable } = await import('svelte/store');
	return { session: writable(null), loadSession: mocks.loadSession };
});

import Layout from './+layout.svelte';
import { session } from '$lib/stores/auth';

const children = createRawSnippet(() => ({ render: () => '<p>page</p>' }));

function signIn(role: 'owner' | 'admin' | 'member' | null) {
	session.set(
		role
			? {
					sub: 'u1',
					org_id: 'o1',
					role,
					name: null,
					email: `${role}@example.org`,
					org_name: null
				}
			: null
	);
}

async function renderLayout() {
	render(Layout, { children });
	await tick();
}

const main = () => screen.getByRole('navigation', { name: 'Main' });

beforeEach(() => {
	vi.clearAllMocks();
	signIn(null);
});

describe('root layout header', () => {
	it('loads the session on mount', async () => {
		await renderLayout();
		expect(mocks.loadSession).toHaveBeenCalledOnce();
	});

	it('signed out: no app links or Sign Out; About and Sign In to the hub', async () => {
		await renderLayout();
		expect(within(main()).queryByRole('link')).toBeNull();
		expect(screen.queryByRole('button', { name: 'Sign Out' })).toBeNull();
		const header = screen.getByRole('banner');
		expect(within(header).getByRole('link', { name: 'About' })).toBeTruthy();
		await fireEvent.click(within(header).getByRole('button', { name: 'Sign In' }));
		expect(mocks.redirectToLogin).toHaveBeenCalledOnce();
	});

	it('signed in: the data links, the current page marked, the user and their role', async () => {
		signIn('member');
		await renderLayout();
		for (const name of [
			'Dashboard',
			'Cases',
			'Notices',
			'Offenders',
			'Agencies',
			'Reports',
			'Help'
		]) {
			expect(within(main()).getByRole('link', { name })).toBeTruthy();
		}
		expect(within(main()).getByRole('link', { name: 'Cases' }).getAttribute('aria-current')).toBe(
			'page'
		);
		expect(screen.getByText('member@example.org')).toBeTruthy();
	});

	it('signed in: the Apps menu leads back to the hub (#52)', async () => {
		signIn('member');
		await renderLayout();
		await fireEvent.click(within(main()).getByRole('button', { name: 'Apps' }));
		const hub = screen.getAllByRole('link', { name: 'Hub' })[0];
		expect(hub.getAttribute('href')).toMatch(/\/dashboard$/);
	});

	it('signed out: no Apps menu', async () => {
		await renderLayout();
		expect(within(main()).queryByRole('button', { name: 'Apps' })).toBeNull();
	});

	it('Sign Out calls the C15 sign-out', async () => {
		signIn('member');
		await renderLayout();
		await fireEvent.click(screen.getAllByRole('button', { name: 'Sign Out' })[0]);
		expect(mocks.signOut).toHaveBeenCalledOnce();
	});

	it('has the footer with the public pages', async () => {
		await renderLayout();
		const footer = screen.getByRole('navigation', { name: 'Footer' });
		for (const name of ['About', 'Privacy', 'Terms', 'Contact']) {
			expect(within(footer).getByRole('link', { name })).toBeTruthy();
		}
	});
});
