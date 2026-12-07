<script lang="ts">
	// The admin app's root layout (APP_ROLE=admin; admin-production-split.md §4.7),
	// under the design kit's shared header and footer. Sign-in is GitHub through
	// oauth2-proxy at the edge, not the hub, so there is no hub user here: the
	// header shows none, and Sign Out (not shown without a user) is oauth2-proxy's.
	import '../app.css';
	import type { Snippet } from 'svelte';
	import { page } from '$app/state';
	import { QueryClientProvider } from '@tanstack/svelte-query';
	import { queryClient } from '$lib/query/client';
	import SertantaiHeader, { type NavItem } from '$lib/sertantai/SertantaiHeader.svelte';
	import SertantaiFooter from '$lib/sertantai/SertantaiFooter.svelte';

	let { children }: { children: Snippet } = $props();

	// No "Overview" link: the kit marks a link active on every path under it, and
	// every admin page is under /admin. The app name (homeHref) goes to the overview.
	const links: NavItem[] = [
		{ href: '/admin/releases', label: 'Releases' },
		{
			label: 'Scraping',
			items: [
				{ href: '/admin/scrape', label: 'Scrape' },
				{ href: '/admin/scrape-sessions', label: 'Sessions' },
				{ href: '/admin/config/scraping', label: 'Schedules' }
			]
		},
		{
			label: 'Data',
			items: [
				{ href: '/admin/offenders/reviews', label: 'Offender reviews' },
				{ href: '/admin/duplicates', label: 'Duplicates' },
				{ href: '/admin/agencies', label: 'Agencies' }
			]
		},
		{ href: '/admin/config', label: 'Config' }
	];

	const signOut = () => window.location.assign('/oauth2/sign_out');
</script>

<div class="flex min-h-screen flex-col">
	<SertantaiHeader
		appName="Enforcement admin"
		homeHref="/admin"
		path={page.url.pathname}
		{links}
		user={null}
		apps={[]}
		onSignOut={signOut}
	/>
	<div class="flex-1">
		{#if queryClient}
			<QueryClientProvider client={queryClient}>
				{@render children()}
			</QueryClientProvider>
		{:else}
			{@render children()}
		{/if}
	</div>
	<SertantaiFooter />
</div>
