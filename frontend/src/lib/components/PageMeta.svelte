<script lang="ts">
	import { PUBLIC_PAGES, SITE_NAME, SITE_URL, type PublicPath } from '$lib/seo';

	export let path: PublicPath;

	$: meta = PUBLIC_PAGES[path];
	$: url = `${SITE_URL}${path}`;
</script>

<svelte:head>
	<title>{meta.title}</title>
	<meta name="description" content={meta.description} />
	<link rel="canonical" href={url} />
	<meta property="og:site_name" content={SITE_NAME} />
	<meta property="og:title" content={meta.title} />
	<meta property="og:description" content={meta.description} />
	<meta property="og:url" content={url} />
	<meta property="og:type" content="website" />
</svelte:head>
