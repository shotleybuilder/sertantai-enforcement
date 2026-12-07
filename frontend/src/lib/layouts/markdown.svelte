<script lang="ts">
	import { page } from '$app/state';
	import PageMeta from '$lib/components/PageMeta.svelte';
	import { isPrerenderedPath } from '$lib/seo';

	// mdsvex passes frontmatter as props; head tags come from $lib/seo instead
	// so every public page's title and description live in one place.
	export let title = 'Sertantai Enforcement';
	export let description = '';
</script>

{#if isPrerenderedPath(page.url.pathname)}
	<PageMeta path={page.url.pathname} />
{/if}

<svelte:head>
	{#if !isPrerenderedPath(page.url.pathname)}
		<title>{title} | Sertantai Enforcement</title>
		{#if description}<meta name="description" content={description} />{/if}
	{/if}
</svelte:head>

<main class="container mx-auto px-4 py-8 max-w-4xl">
	<!-- Markdown content with Tailwind Typography; colours from the kit tokens (app.css) -->
	<article class="prose prose-lg max-w-none">
		<slot />
	</article>
</main>
