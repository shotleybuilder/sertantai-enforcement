// Master: sertantai-hub devkit/design/SertantaiHeader.test.ts (runs from each app's copy).
// jsdom applies no CSS, so the desktop row and the mobile menu (when open) are
// both in the DOM; queries scope to one of them.
import { describe, it, expect, vi, afterEach } from 'vitest';
import { render, screen, fireEvent, within } from '@testing-library/svelte';
import { createRawSnippet } from 'svelte';
import SertantaiHeader, { type NavItem } from './SertantaiHeader.svelte';

afterEach(() => {
	localStorage.clear();
	document.documentElement.removeAttribute('data-theme');
});

const links: NavItem[] = [
	{ href: '/dashboard', label: 'Dashboard' },
	{ href: '/settings/security', label: 'Settings' },
	{
		label: 'Plans',
		items: [
			{ href: '/flower-meadow', label: 'Flower Meadow' },
			{ href: '/atlantic-rainforest', label: 'Atlantic Rainforest' }
		]
	}
];

const signedOut = createRawSnippet(() => ({
	render: () => '<a href="/login">Sign In</a>'
}));

function setup(over: Record<string, unknown> = {}) {
	const onSignOut = vi.fn();
	const r = render(SertantaiHeader, {
		appName: 'Sertantai',
		homeHref: '/',
		path: '/dashboard',
		links,
		user: { email: 'owner@example.org', role: 'owner' },
		onSignOut,
		signedOut,
		...over
	});
	return { ...r, onSignOut };
}

const main = () => screen.getByRole('navigation', { name: 'Main' });

describe('SertantaiHeader', () => {
	it('signed out: renders the signedOut snippet and no user', () => {
		setup({ user: null });
		expect(screen.getByRole('link', { name: 'Sign In' })).toBeTruthy();
		expect(screen.queryByText('owner@example.org')).toBeNull();
		expect(screen.queryByRole('button', { name: 'Sign Out' })).toBeNull();
	});

	it('signed in: shows the email, the role and the links', () => {
		setup();
		expect(screen.getByText('owner@example.org')).toBeTruthy();
		expect(screen.getByText('owner')).toBeTruthy();
		expect(within(main()).getByRole('link', { name: 'Dashboard' })).toBeTruthy();
		expect(within(main()).getByRole('link', { name: 'Settings' })).toBeTruthy();
		expect(screen.queryByRole('link', { name: 'Sign In' })).toBeNull();
	});

	it('marks only the link matching the path as current', () => {
		setup({ path: '/settings/security' });
		const current = within(main())
			.getAllByRole('link')
			.filter((a) => a.getAttribute('aria-current') === 'page');
		expect(current.map((a) => a.textContent?.trim())).toEqual(['Settings']);
	});

	it('marks a parent link current on a sub-path, but not home', () => {
		setup({
			path: '/dashboard/x',
			links: [
				{ href: '/', label: 'Home' },
				{ href: '/dashboard', label: 'Dashboard' }
			]
		});
		expect(
			within(main()).getByRole('link', { name: 'Dashboard' }).getAttribute('aria-current')
		).toBe('page');
		expect(within(main()).getByRole('link', { name: 'Home' }).hasAttribute('aria-current')).toBe(
			false
		);
	});

	it('marks only the longest matching parent current', () => {
		setup({
			homeHref: '/app',
			path: '/app/practice/3',
			links: [
				{ href: '/app', label: 'Overview' },
				{ href: '/app/practice', label: 'Practice' }
			]
		});
		const current = within(main())
			.getAllByRole('link')
			.filter((a) => a.getAttribute('aria-current') === 'page');
		expect(current.map((a) => a.textContent?.trim())).toEqual(['Practice']);
	});

	it('marks homeHref only on an exact match', () => {
		setup({
			homeHref: '/admin',
			path: '/admin/users',
			links: [
				{ href: '/admin', label: 'Overview' },
				{ href: '/admin/users', label: 'Users' }
			]
		});
		const current = within(main())
			.getAllByRole('link')
			.filter((a) => a.getAttribute('aria-current') === 'page');
		expect(current.map((a) => a.textContent?.trim())).toEqual(['Users']);
	});

	it('lights no link when only homeHref is a parent', () => {
		setup({
			homeHref: '/admin',
			path: '/admin/other',
			links: [{ href: '/admin', label: 'Overview' }]
		});
		expect(
			within(main()).getByRole('link', { name: 'Overview' }).hasAttribute('aria-current')
		).toBe(false);
	});

	it('opens a group by its button and closes it with Escape', async () => {
		setup();
		const button = within(main()).getByRole('button', { name: 'Plans' });
		expect(button.getAttribute('aria-expanded')).toBe('false');
		expect(screen.queryByRole('link', { name: 'Flower Meadow' })).toBeNull();

		await fireEvent.click(button);
		expect(button.getAttribute('aria-expanded')).toBe('true');
		expect(screen.getByRole('link', { name: 'Flower Meadow' })).toBeTruthy();

		await fireEvent.keyDown(window, { key: 'Escape' });
		expect(button.getAttribute('aria-expanded')).toBe('false');
		expect(screen.queryByRole('link', { name: 'Flower Meadow' })).toBeNull();
	});

	it('closes a group on a click outside the header', async () => {
		setup();
		const button = within(main()).getByRole('button', { name: 'Plans' });
		await fireEvent.click(button);
		await fireEvent.click(document.body);
		expect(button.getAttribute('aria-expanded')).toBe('false');
	});

	it('calls onSignOut from the Sign Out button', async () => {
		const { onSignOut } = setup();
		await fireEvent.click(screen.getByRole('button', { name: 'Sign Out' }));
		expect(onSignOut).toHaveBeenCalledOnce();
	});

	it('toggles the mobile menu', async () => {
		setup();
		const menu = screen.getByRole('button', { name: 'Menu' });
		expect(menu.getAttribute('aria-expanded')).toBe('false');
		expect(document.getElementById('sx-mobile-menu')).toBeNull();

		await fireEvent.click(menu);
		expect(menu.getAttribute('aria-expanded')).toBe('true');
		const panel = document.getElementById('sx-mobile-menu') as HTMLElement;
		expect(within(panel).getByRole('link', { name: 'Flower Meadow' })).toBeTruthy();
		expect(within(panel).getByRole('button', { name: 'Sign Out' })).toBeTruthy();

		await fireEvent.click(menu);
		expect(document.getElementById('sx-mobile-menu')).toBeNull();
	});

	it('has no app switcher without apps', () => {
		setup();
		expect(within(main()).queryByRole('button', { name: 'Apps' })).toBeNull();
	});

	it('lists the apps it is given', async () => {
		setup({
			apps: [
				{ key: 'hub', label: 'Hub', href: 'https://sertantai.com/dashboard' },
				{ key: 'sif', label: 'SIF', href: 'https://sif.sertantai.com' }
			]
		});
		await fireEvent.click(within(main()).getByRole('button', { name: 'Apps' }));
		expect(screen.getByRole('link', { name: 'SIF' }).getAttribute('href')).toBe(
			'https://sif.sertantai.com'
		);
	});

	it('keeps the page width by default, and drops it when wide', () => {
		const { container, unmount } = setup();
		const row = () => container.querySelector('header > div');
		expect(row()?.className).toContain('max-w-page');
		unmount();
		const wide = setup({ wide: true });
		expect(wide.container.querySelector('header > div')?.className).not.toContain('max-w-');
	});

	it('truncates a long email and keeps it whole in its title', () => {
		setup({ user: { email: 'a.very.long.address@example.org', role: 'member' } });
		const email = screen.getByText('a.very.long.address@example.org');
		expect(email.className).toContain('truncate');
		expect(email.getAttribute('title')).toBe('a.very.long.address@example.org');
	});

	it('keeps links and Sign Out on one line', () => {
		setup();
		expect(within(main()).getByRole('link', { name: 'Dashboard' }).className).toContain(
			'whitespace-nowrap'
		);
		expect(within(main()).getByRole('button', { name: /Plans/ }).className).toContain(
			'whitespace-nowrap'
		);
		expect(screen.getByRole('button', { name: 'Sign Out' }).className).toContain(
			'whitespace-nowrap'
		);
	});
});
