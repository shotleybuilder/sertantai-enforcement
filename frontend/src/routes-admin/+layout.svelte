<script lang="ts">
	// The admin app's root layout (APP_ROLE=admin; admin-production-split.md §4.7)
	import '../app.css';
	import { QueryClientProvider } from '@tanstack/svelte-query';
	import { queryClient } from '$lib/query/client';
</script>

{#if queryClient}
	<QueryClientProvider client={queryClient}>
		<slot />
	</QueryClientProvider>
{:else}
	<slot />
{/if}
