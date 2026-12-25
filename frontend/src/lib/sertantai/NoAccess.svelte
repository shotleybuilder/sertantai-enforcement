<script lang="ts">
	// Sertantai design kit: the page an app shows a signed-in user without its app
	// role. Place it inside a PageShell width="narrow" (it has no <main> of its own).
	// Master: sertantai-hub devkit/design/NoAccess.svelte.
	let {
		title = 'No access',
		message,
		backHref,
		backLabel = 'Back to the hub'
	}: { title?: string; message: string; backHref: string; backLabel?: string } = $props();
</script>

<div class="mx-auto max-w-lg py-8">
	<div class="sx-card p-6">
		<h1 class="text-lg font-semibold text-ink">{title}</h1>
		<p class="mt-2 text-sm text-ink-soft">{message}</p>
		<a href={backHref} class="sx-btn sx-btn-primary mt-5">{backLabel}</a>
	</div>
</div>
