<script lang="ts">
	// Sertantai help kit: the mdsvex layout for an app's /help pages. mdsvex passes
	// each page's frontmatter as props and its Markdown as the content (children).
	// The index page sets `index: true` (no back link). Colours come only from the
	// design kit's tokens, so it works in light and dark.
	// Master: sertantai-hub devkit/help/HelpPage.svelte (README: devkit/help/README.md).
	import type { Snippet } from 'svelte';
	import PageShell from '../PageShell.svelte';
	import PageHeader from '../PageHeader.svelte';

	// `covers` (the routes a page explains) and `layout` are read by the checks only.
	let {
		title,
		description = '',
		verified = '',
		index = false,
		children
	}: {
		title: string;
		description?: string;
		verified?: string | Date;
		index?: boolean;
		covers?: string[];
		layout?: string;
		children?: Snippet;
	} = $props();

	// YAML reads an unquoted `verified: 2026-12-14` as a Date: show the day only.
	let checked = $derived(
		verified instanceof Date ? verified.toISOString().slice(0, 10) : String(verified ?? '').slice(0, 10)
	);
</script>

<svelte:head>
	<title>{title} · Help · Sertantai</title>
	{#if description}<meta name="description" content={description} />{/if}
</svelte:head>

<PageShell width="narrow">
	<PageHeader {title} subtitle={description || null} back={index ? null : { href: '/help', label: 'Help' }} />
	<article class="sx-help">
		{@render children?.()}
	</article>
	{#if checked}
		<p class="mt-10 border-t border-line pt-4 text-sm text-muted">Last checked {checked}</p>
	{/if}
</PageShell>

<style>
	.sx-help {
		color: var(--sx-ink);
		line-height: 1.65;
	}
	.sx-help :global(h2) {
		margin: 2rem 0 0.75rem;
		font-size: 1.25rem;
		font-weight: 600;
		color: var(--sx-ink);
	}
	.sx-help :global(h3) {
		margin: 1.5rem 0 0.5rem;
		font-size: 1.05rem;
		font-weight: 600;
		color: var(--sx-ink);
	}
	.sx-help :global(p),
	.sx-help :global(ul),
	.sx-help :global(ol) {
		margin: 0 0 1rem;
	}
	.sx-help :global(ul) {
		list-style: disc;
		padding-left: 1.5rem;
	}
	.sx-help :global(ol) {
		list-style: decimal;
		padding-left: 1.5rem;
	}
	.sx-help :global(li) {
		margin: 0.25rem 0;
	}
	.sx-help :global(a) {
		color: var(--sx-brand);
		text-decoration: underline;
		text-underline-offset: 2px;
	}
	.sx-help :global(a:hover) {
		color: var(--sx-brand-strong);
	}
	.sx-help :global(strong) {
		font-weight: 600;
		color: var(--sx-ink);
	}
	.sx-help :global(code) {
		padding: 0.1rem 0.3rem;
		border-radius: 0.25rem;
		background: var(--sx-sunken);
		font-size: 0.9em;
		overflow-wrap: anywhere;
	}
	.sx-help :global(pre) {
		margin: 0 0 1rem;
		padding: 0.75rem 1rem;
		border-radius: 0.375rem;
		background: var(--sx-sunken);
		overflow-x: auto;
	}
	.sx-help :global(pre code) {
		padding: 0;
		background: none;
	}
	.sx-help :global(table) {
		display: block;
		overflow-x: auto;
		margin: 0 0 1rem;
		border-collapse: collapse;
	}
	.sx-help :global(th),
	.sx-help :global(td) {
		padding: 0.4rem 0.75rem;
		border: 1px solid var(--sx-line);
		text-align: left;
		vertical-align: top;
	}
	.sx-help :global(th) {
		background: var(--sx-sunken);
		font-weight: 600;
	}
	.sx-help :global(blockquote) {
		margin: 0 0 1rem;
		padding: 0.5rem 1rem;
		border-left: 3px solid var(--sx-line-strong);
		color: var(--sx-ink-soft);
	}
</style>
