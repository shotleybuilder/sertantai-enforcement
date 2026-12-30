<script lang="ts">
	// The tenant site's root layout: the design kit's shared header and footer
	// (src/lib/sertantai/, hub devkit/design) around every page.
	import '../app.css';
	import { onMount, type Snippet } from 'svelte';
	import { page } from '$app/state';
	import { QueryClientProvider } from '@tanstack/svelte-query';
	import { queryClient } from '$lib/query/client';
	import { loadSession, session } from '$lib/stores/auth';
	import { redirectToLogin } from '$lib/auth/refresh';
	import { signOut } from '$lib/auth/signout';
	import SertantaiHeader, { type NavItem } from '$lib/sertantai/SertantaiHeader.svelte';
	import SertantaiFooter from '$lib/sertantai/SertantaiFooter.svelte';
	import { appSwitcher } from '$lib/sertantai/apps';
	import { PUBLIC_HUB_URL } from '$app/env/public';

	let { children }: { children: Snippet } = $props();

	// The claims, for the header's user and links. Loading never redirects: a
	// signed-out visitor on a public page just sees Sign In.
	onMount(() => {
		void loadSession();
	});

	const links: NavItem[] = [
		{ href: '/dashboard', label: 'Dashboard' },
		{ href: '/cases', label: 'Cases' },
		{ href: '/notices', label: 'Notices' },
		{ href: '/offenders', label: 'Offenders' },
		{ href: '/agencies', label: 'Agencies' },
		{ href: '/reports', label: 'Reports' },
		{
			label: 'More',
			items: [
				{ href: '/offences', label: 'Offences' },
				{ href: '/legislation', label: 'Legislation' }
			]
		},
		// The fleet help (#60, hub devkit/help/README.md §1): last, as there's no Settings.
		{ href: '/help', label: 'Help' }
	];

	// The Apps menu (#52): Hub only. The gated apps need the token's `apps`
	// claim, which GET /api/session doesn't return, and this app's env has no
	// other app's origin.
	const apps = appSwitcher({ current: 'enforcement', urls: { hub: PUBLIC_HUB_URL } });

	let user = $derived($session?.email ? { email: $session.email, role: $session.role } : null);

	const footerLinks = [
		{ href: '/about', label: 'About' },
		{ href: '/help', label: 'Help' },
		{ href: '/support', label: 'Support' },
		{ href: '/contact', label: 'Contact' },
		{ href: '/privacy', label: 'Privacy' },
		{ href: '/terms', label: 'Terms' }
	];
</script>

{#snippet signedOut()}
	<a href="/about" class="text-ink-soft hover:text-ink">About</a>
	<button type="button" class="sx-btn sx-btn-primary px-3 py-1.5" onclick={redirectToLogin}>
		Sign In
	</button>
{/snippet}

<div class="flex min-h-screen flex-col">
	<SertantaiHeader
		appName="Enforcement"
		homeHref="/"
		path={page.url.pathname}
		links={user ? links : []}
		{user}
		apps={user ? apps : []}
		onSignOut={() => void signOut()}
		{signedOut}
	/>
	<div class="flex-1">
		{#if queryClient}
			<QueryClientProvider client={queryClient}>
				{@render children()}
			</QueryClientProvider>
		{:else}
			<!-- SSR fallback -->
			{@render children()}
		{/if}
	</div>
	<SertantaiFooter links={footerLinks} />
</div>
