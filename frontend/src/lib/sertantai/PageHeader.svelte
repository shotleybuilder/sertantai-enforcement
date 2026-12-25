<script lang="ts" module>
	export type BackLink = { href: string; label: string };
</script>

<script lang="ts">
	// Sertantai design kit: the page's title row. The page's only <h1>; other
	// headings on the page start at <h2>. Page tools (the primary action, search,
	// filters) go in `actions`, never in the shared header. Tabs go in `children`.
	// Master: sertantai-hub devkit/design/PageHeader.svelte.
	import type { Snippet } from 'svelte';

	let {
		title,
		count = null,
		subtitle = null,
		back = null,
		actions,
		children
	}: {
		title: string;
		count?: number | string | null;
		subtitle?: string | null;
		back?: BackLink | null;
		actions?: Snippet;
		children?: Snippet;
	} = $props();
</script>

<header class="mb-6">
	{#if back}
		<a href={back.href} class="mb-2 inline-block text-sm text-brand hover:text-brand-strong">
			← {back.label}
		</a>
	{/if}
	<div class="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
		<div class="min-w-0">
			<h1 class="text-2xl font-semibold text-ink">
				{title}
				{#if count !== null && count !== undefined}
					<span class="ml-1 text-base font-normal text-muted">{count}</span>
				{/if}
			</h1>
			{#if subtitle}
				<p class="mt-1 text-ink-soft">{subtitle}</p>
			{/if}
		</div>
		{#if actions}
			<div class="flex flex-wrap items-center gap-2">{@render actions()}</div>
		{/if}
	</div>
	{#if children}
		<div class="mt-4">{@render children()}</div>
	{/if}
</header>
