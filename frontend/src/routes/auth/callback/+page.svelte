<script lang="ts">
	// The hub's Enforcement tile lands here after sign-in (split step 7, #15).
	// The session is the HttpOnly `sertantai_token` cookie: there is no token in
	// the URL, and a `token` param from an old link is ignored. A same-site
	// `dest` is kept; anything else goes to the cases.
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';
	import { page } from '$app/stores';
	import { safeDest } from '$lib/auth/redirect';
	import { loadSession } from '$lib/stores/auth';

	onMount(async () => {
		await loadSession();
		goto(safeDest($page.url.searchParams.get('dest')), { replaceState: true });
	});
</script>

<div class="flex min-h-screen items-center justify-center bg-gray-50">
	<div class="text-gray-600">Signing in...</div>
</div>
