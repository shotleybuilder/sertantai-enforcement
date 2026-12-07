<script lang="ts">
	// Sertantai design kit: the mark (a leaf whose vein is a tick; brand option A,
	// Moss). Master: sertantai-hub devkit/design/SertantaiMark.svelte.
	// title '' makes it decorative (beside the wordmark, say).
	let { size = 24, title = 'Sertantai' }: { size?: number; title?: string } = $props();
</script>

<svg
	width={size}
	height={size}
	viewBox="0 0 32 32"
	role={title ? 'img' : undefined}
	aria-hidden={title ? undefined : 'true'}
	class="shrink-0"
>
	{#if title}<title>{title}</title>{/if}
	<path d="M5 27C5 12 13.5 4.5 27.5 4.5 27.5 19 20 27 5 27Z" style="fill: var(--sx-brand)" />
	<path
		d="M11 17.5l4.2 4.2 8.3-9.2"
		style="stroke: var(--sx-on-solid)"
		fill="none"
		stroke-width="2.6"
		stroke-linecap="round"
		stroke-linejoin="round"
	/>
</svg>
