<script lang="ts">
	// Sertantai design kit: the shared footer. Master: sertantai-hub
	// devkit/design/SertantaiFooter.svelte.
	import SertantaiMark from './SertantaiMark.svelte';

	let {
		links = [],
		wide = false
	}: {
		links?: { href: string; label: string }[];
		/** Full width, as the header's `wide`, for an app whose pages are PageShell `full`. */
		wide?: boolean;
	} = $props();
	const year = new Date().getFullYear();
</script>

<footer class="mt-auto border-t border-line bg-raised">
	<div
		class="mx-auto flex flex-wrap items-center justify-between gap-3 px-4 py-6 text-sm text-muted sm:px-6 lg:px-8 {wide
			? ''
			: 'max-w-page'}"
		data-wide={wide}
	>
		<div class="flex items-center gap-2">
			<SertantaiMark size={18} title="" />
			<span>© {year} Spongl Ltd</span>
		</div>
		{#if links.length}
			<nav aria-label="Footer">
				<ul class="flex flex-wrap gap-x-5 gap-y-1">
					{#each links as link (link.href)}
						<li><a href={link.href} class="hover:text-ink">{link.label}</a></li>
					{/each}
				</ul>
			</nav>
		{/if}
	</div>
</footer>
