<script lang="ts">
	/**
	 * The Data page is retired (session 2026-12-28, gridlite for the other
	 * tables): Cases and Notices hold every record on GridLite. Old links and
	 * bookmarks land on Cases.
	 */
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';

	onMount(() => {
		goto('/cases', { replaceState: true });
	});
</script>

<svelte:head>
	<title>Cases | EHS Enforcement</title>
</svelte:head>

<p class="py-12 text-center text-ink-soft">
	All data now lives in <a href="/cases" class="text-brand hover:text-brand-strong">Cases</a> and
	<a href="/notices" class="text-brand hover:text-brand-strong">Notices</a>.
</p>
