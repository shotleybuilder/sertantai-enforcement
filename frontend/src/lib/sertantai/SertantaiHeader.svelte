<script lang="ts" module>
	export type NavLink = { href: string; label: string };
	export type NavGroup = { label: string; items: NavLink[] };
	export type NavItem = NavLink | NavGroup;
	export type AppLink = { key: string; label: string; href: string };
	export type HeaderUser = { email: string; role?: string | null };
</script>

<script lang="ts">
	// Sertantai design kit: the shared header (mark, app name, nav, app switcher,
	// theme, user and sign-out). Props only: the app maps its own auth store in.
	// Master: sertantai-hub devkit/design/SertantaiHeader.svelte.
	import type { Snippet } from 'svelte';
	import SertantaiMark from './SertantaiMark.svelte';
	import ThemeToggle from './ThemeToggle.svelte';

	let {
		appName,
		homeHref,
		path,
		links = [],
		user = null,
		apps = [],
		onSignOut,
		signedOut
	}: {
		appName: string;
		homeHref: string;
		path: string;
		links?: NavItem[];
		user?: HeaderUser | null;
		apps?: AppLink[];
		onSignOut: () => void;
		signedOut?: Snippet;
	} = $props();

	// The open disclosure: a group's label, 'apps', or null. The mobile menu is separate.
	let open: string | null = $state(null);
	let mobileOpen = $state(false);
	let header: HTMLElement | undefined = $state();

	const isGroup = (item: NavItem): item is NavGroup => 'items' in item;

	function isCurrent(href: string): boolean {
		if (href === path) return true;
		return href !== '/' && path.startsWith(href + '/');
	}

	function toggle(key: string) {
		open = open === key ? null : key;
	}

	function closeAll() {
		open = null;
		mobileOpen = false;
	}

	function onKeydown(event: KeyboardEvent) {
		if (event.key === 'Escape') closeAll();
	}

	function onWindowClick(event: MouseEvent) {
		if (open && header && !header.contains(event.target as Node)) open = null;
	}

	const linkClass = (href: string) =>
		isCurrent(href)
			? 'text-brand border-b-2 border-brand pb-0.5'
			: 'text-ink-soft hover:text-ink border-b-2 border-transparent pb-0.5';
</script>

<svelte:window onkeydown={onKeydown} onclick={onWindowClick} />

<header bind:this={header} class="border-b border-line bg-raised">
	<div class="mx-auto flex h-14 max-w-7xl items-center gap-4 px-4 sm:px-6 lg:px-8">
		<a href={homeHref} class="flex shrink-0 items-center gap-2 font-semibold text-ink">
			<SertantaiMark size={24} title="" />
			<span>{appName}</span>
		</a>

		<nav aria-label="Main" class="hidden items-center gap-5 text-sm md:flex">
			{#each links as item (isGroup(item) ? `g:${item.label}` : item.href)}
				{#if isGroup(item)}
					<div class="relative">
						<button
							type="button"
							class="flex items-center gap-1 text-ink-soft hover:text-ink"
							aria-expanded={open === item.label}
							onclick={() => toggle(item.label)}
						>
							{item.label}
							<svg
								class="h-3.5 w-3.5"
								viewBox="0 0 24 24"
								fill="none"
								stroke="currentColor"
								stroke-width="2"
								aria-hidden="true"
							>
								<path d="M19 9l-7 7-7-7" />
							</svg>
						</button>
						{#if open === item.label}
							<ul
								class="absolute top-full left-0 z-50 mt-2 w-52 rounded-md border border-line bg-raised py-1 shadow-lg"
							>
								{#each item.items as sub (sub.href)}
									<li>
										<a
											href={sub.href}
											class="block px-4 py-2 text-ink-soft hover:bg-sunken hover:text-ink"
											aria-current={isCurrent(sub.href) ? 'page' : undefined}
											onclick={closeAll}
										>
											{sub.label}
										</a>
									</li>
								{/each}
							</ul>
						{/if}
					</div>
				{:else}
					<a
						href={item.href}
						class={linkClass(item.href)}
						aria-current={isCurrent(item.href) ? 'page' : undefined}
					>
						{item.label}
					</a>
				{/if}
			{/each}

			{#if apps.length}
				<div class="relative">
					<button
						type="button"
						class="flex items-center gap-1 text-ink-soft hover:text-ink"
						aria-expanded={open === 'apps'}
						onclick={() => toggle('apps')}
					>
						Apps
						<svg
							class="h-3.5 w-3.5"
							viewBox="0 0 24 24"
							fill="none"
							stroke="currentColor"
							stroke-width="2"
							aria-hidden="true"
						>
							<path d="M19 9l-7 7-7-7" />
						</svg>
					</button>
					{#if open === 'apps'}
						<ul
							class="absolute top-full left-0 z-50 mt-2 w-52 rounded-md border border-line bg-raised py-1 shadow-lg"
						>
							{#each apps as app (app.key)}
								<li>
									<a
										href={app.href}
										class="block px-4 py-2 text-ink-soft hover:bg-sunken hover:text-ink"
										onclick={closeAll}
									>
										{app.label}
									</a>
								</li>
							{/each}
						</ul>
					{/if}
				</div>
			{/if}
		</nav>

		<div class="flex-1"></div>

		<div class="hidden items-center gap-3 text-sm md:flex">
			<ThemeToggle />
			{#if user}
				<span class="text-muted">{user.email}</span>
				{#if user.role}
					<span class="sx-badge">{user.role}</span>
				{/if}
				<button type="button" class="text-muted hover:text-ink" onclick={onSignOut}>
					Sign Out
				</button>
			{:else if signedOut}
				{@render signedOut()}
			{/if}
		</div>

		<button
			type="button"
			class="rounded-md p-1.5 text-ink-soft hover:bg-sunken md:hidden"
			aria-label="Menu"
			aria-expanded={mobileOpen}
			aria-controls="sx-mobile-menu"
			onclick={() => (mobileOpen = !mobileOpen)}
		>
			<svg
				class="h-5 w-5"
				viewBox="0 0 24 24"
				fill="none"
				stroke="currentColor"
				stroke-width="2"
				aria-hidden="true"
			>
				<path d="M4 7h16M4 12h16M4 17h16" />
			</svg>
		</button>
	</div>

	{#if mobileOpen}
		<div id="sx-mobile-menu" class="grid gap-1 border-t border-line px-4 py-3 text-sm md:hidden">
			{#each links as item (isGroup(item) ? `g:${item.label}` : item.href)}
				{#if isGroup(item)}
					<div class="pt-2 text-xs font-medium tracking-wide text-muted uppercase">
						{item.label}
					</div>
					{#each item.items as sub (sub.href)}
						<a
							href={sub.href}
							class="rounded px-2 py-1.5 text-ink-soft hover:bg-sunken"
							aria-current={isCurrent(sub.href) ? 'page' : undefined}
							onclick={closeAll}
						>
							{sub.label}
						</a>
					{/each}
				{:else}
					<a
						href={item.href}
						class="rounded px-2 py-1.5 hover:bg-sunken {isCurrent(item.href)
							? 'font-medium text-brand'
							: 'text-ink-soft'}"
						aria-current={isCurrent(item.href) ? 'page' : undefined}
						onclick={closeAll}
					>
						{item.label}
					</a>
				{/if}
			{/each}
			{#if apps.length}
				<div class="pt-2 text-xs font-medium tracking-wide text-muted uppercase">Apps</div>
				{#each apps as app (app.key)}
					<a
						href={app.href}
						class="rounded px-2 py-1.5 text-ink-soft hover:bg-sunken"
						onclick={closeAll}
					>
						{app.label}
					</a>
				{/each}
			{/if}
			<div class="mt-2 flex flex-wrap items-center gap-3 border-t border-line pt-3">
				<ThemeToggle />
				{#if user}
					<span class="text-muted">{user.email}</span>
					{#if user.role}
						<span class="sx-badge">{user.role}</span>
					{/if}
					<button type="button" class="text-muted hover:text-ink" onclick={onSignOut}>
						Sign Out
					</button>
				{:else if signedOut}
					{@render signedOut()}
				{/if}
			</div>
		</div>
	{/if}
</header>
