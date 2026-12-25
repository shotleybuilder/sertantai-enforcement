<script lang="ts" module>
	export type PageWidth = 'narrow' | 'default' | 'full';
</script>

<script lang="ts">
	// Sertantai design kit: the page's one width container and its <main>.
	// narrow (max-w-3xl): forms, settings, sign-in cards, NoAccess.
	// default (max-w-page, the header's width): most pages.
	// full (no max width): data tables, maps, marketing bands.
	// flush: no padding, for pages whose full-width bands pad themselves (marketing).
	// Master: sertantai-hub devkit/design/PageShell.svelte.
	import type { Snippet } from 'svelte';

	let {
		width = 'default',
		flush = false,
		children
	}: { width?: PageWidth; flush?: boolean; children: Snippet } = $props();

	const WIDTHS: Record<PageWidth, string> = {
		narrow: 'max-w-3xl',
		default: 'max-w-page',
		full: ''
	};
</script>

<main
	class="mx-auto w-full {flush ? '' : 'px-4 py-8 sm:px-6 lg:px-8'} {WIDTHS[width]}"
	data-width={width}
>
	{@render children()}
</main>
