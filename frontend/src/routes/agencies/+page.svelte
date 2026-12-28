<script lang="ts">
	import PageShell from '$lib/sertantai/PageShell.svelte';
	import PageHeader from '$lib/sertantai/PageHeader.svelte';
	import { onMount } from 'svelte';
	import { agenciesStore } from '$lib/stores/agencies';
	import { agenciesState, loadAgencies } from '$lib/data/agencies';

	// Reactive data
	$: agencies = $agenciesStore || [];
	$: syncProgress = $agenciesState;
	$: loading = syncProgress.phase === 'loading';

	onMount(() => {
		loadAgencies().catch(() => {
			// agenciesState carries the error for the page
		});
	});

	// Agency display helpers
	function getAgencyDescription(code: string): string {
		const descriptions: Record<string, string> = {
			hse: 'Responsible for workplace health, safety and welfare regulations in Great Britain',
			ea: 'Protects and improves the environment in England',
			orr: 'Regulates the UK railway and road industries',
			onr: 'Regulates nuclear safety and security in the UK'
		};
		return descriptions[code] || 'No description available';
	}

	function getAgencyIconClass(code: string): string {
		const icons: Record<string, string> = {
			hse: 'bg-brand-soft text-brand-strong',
			ea: 'bg-ok-soft text-ok-strong',
			orr: 'bg-info-soft text-info-strong',
			onr: 'bg-warn-soft text-warn-strong'
		};
		return icons[code] || 'bg-sunken text-ink-soft';
	}

	function getAgencyIcon(code: string): string {
		const icons: Record<string, string> = {
			hse: '⚠️',
			ea: '🌿',
			orr: '🚆',
			onr: '⚛️'
		};
		return icons[code] || '🏛️';
	}
</script>

<svelte:head>
	<title>Enforcement Agencies | EHS Enforcement Tracker</title>
	<meta name="description" content="UK environmental, health, and safety enforcement agencies" />
</svelte:head>

<PageShell width="default">
	<PageHeader
		title="Enforcement Agencies"
		subtitle="UK agencies responsible for environmental, health, and safety enforcement"
	/>

	<!-- Load Banner -->
	{#if loading}
		<div class="bg-brand-soft border border-brand-soft rounded-lg p-4 mb-6">
			<div class="flex items-center gap-3">
				<div class="animate-spin">
					<svg class="h-5 w-5 text-brand" viewBox="0 0 24 24">
						<circle
							class="opacity-25"
							cx="12"
							cy="12"
							r="10"
							stroke="currentColor"
							stroke-width="4"
							fill="none"
						></circle>
						<path
							class="opacity-75"
							fill="currentColor"
							d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"
						></path>
					</svg>
				</div>
				<span class="text-brand-strong font-medium">Loading agencies...</span>
			</div>
		</div>
	{/if}

	<!-- Error State -->
	{#if syncProgress.error}
		<div class="bg-danger-soft border border-danger-soft rounded-lg p-4 mb-6">
			<p class="text-danger-strong">
				<strong>Error:</strong>
				{syncProgress.error}
			</p>
		</div>
	{/if}

	<!-- Stats Card -->
	{#if agencies.length > 0}
		<div class="bg-raised border border-line rounded-lg p-6 mb-8 shadow-sm">
			<div class="grid grid-cols-1 md:grid-cols-3 gap-6">
				<div>
					<p class="text-sm text-ink-soft mb-1">Total Agencies</p>
					<p class="text-3xl font-bold text-ink">{agencies.length}</p>
				</div>
				<div>
					<p class="text-sm text-ink-soft mb-1">Active Agencies</p>
					<p class="text-3xl font-bold text-ok">
						{agencies.filter((a) => a.enabled).length}
					</p>
				</div>
				<div>
					<p class="text-sm text-ink-soft mb-1">Status</p>
					<p class="text-sm font-medium text-ok">✓ All agencies loaded</p>
				</div>
			</div>
		</div>
	{/if}

	<!-- Empty State -->
	{#if !loading && agencies.length === 0}
		<div class="bg-sunken border-2 border-line rounded-lg p-12 text-center">
			<div class="text-6xl mb-4">🏛️</div>
			<h2 class="text-2xl font-bold text-ink mb-3">No Agencies Found</h2>
			<p class="text-ink-soft max-w-prose mx-auto">
				Enforcement agency data will appear here when available. These agencies are responsible for
				monitoring and enforcing environmental, health, and safety regulations.
			</p>
		</div>
	{/if}

	<!-- Agency Cards Grid -->
	{#if agencies.length > 0}
		<div class="grid grid-cols-1 md:grid-cols-2 gap-6">
			{#each agencies as agency (agency.id)}
				<div
					class="bg-raised border border-line rounded-lg p-6 hover:shadow-lg transition-shadow duration-200"
				>
					<!-- Agency Header -->
					<div class="flex items-start gap-4 mb-4">
						<div
							class={`w-16 h-16 rounded-lg flex items-center justify-center text-3xl ${getAgencyIconClass(agency.code)}`}
						>
							{getAgencyIcon(agency.code)}
						</div>
						<div class="flex-1">
							<h3 class="text-xl font-bold text-ink mb-1">{agency.name}</h3>
							<span
								class="inline-block px-2 py-1 text-xs font-medium rounded-full bg-sunken text-ink-soft uppercase"
							>
								{agency.code}
							</span>
						</div>
					</div>

					<!-- Agency Description -->
					<p class="text-ink-soft mb-4">
						{getAgencyDescription(agency.code)}
					</p>

					<!-- Agency Details -->
					<div class="space-y-2 mb-4">
						{#if agency.base_url}
							<div class="flex items-center gap-2 text-sm">
								<span class="text-muted">Website:</span>
								<a
									href={agency.base_url}
									target="_blank"
									rel="noopener noreferrer"
									class="text-brand hover:text-brand-strong hover:underline"
								>
									{agency.base_url}
								</a>
							</div>
						{/if}
						<div class="flex items-center gap-2 text-sm">
							<span class="text-muted">Status:</span>
							{#if agency.enabled}
								<span class="text-ok font-medium">✓ Active</span>
							{:else}
								<span class="text-muted font-medium">Inactive</span>
							{/if}
						</div>
					</div>

					<!-- Action Buttons -->
					<div class="flex gap-3">
						<a
							href="/cases?agency={agency.code}"
							class="flex-1 text-center px-4 py-2 bg-brand text-on-solid rounded-lg hover:bg-brand-strong transition-colors duration-200 font-medium text-sm"
						>
							View Cases
						</a>
						<a
							href="/notices?agency={agency.code}"
							class="flex-1 text-center px-4 py-2 bg-sunken text-ink-soft rounded-lg hover:bg-line transition-colors duration-200 font-medium text-sm"
						>
							View Notices
						</a>
					</div>
				</div>
			{/each}
		</div>
	{/if}

	<!-- Additional Information -->
	{#if agencies.length > 0}
		<div class="mt-12 bg-brand-soft border border-brand-soft rounded-lg p-6">
			<h3 class="text-lg font-bold text-ink mb-3">About Enforcement Agencies</h3>
			<p class="text-ink-soft mb-3">
				These agencies are responsible for enforcing regulations and ensuring compliance across
				various sectors including health and safety, environmental protection, and transport
				infrastructure.
			</p>
			<p class="text-sm text-ink-soft">
				Each agency maintains public registers of enforcement actions, including prosecutions,
				improvement notices, and prohibition notices issued to businesses and individuals.
			</p>
		</div>
	{/if}
</PageShell>

<style>
	/* Mobile responsive adjustments */
	@media (max-width: 768px) {
		.container {
			padding-left: 1rem;
			padding-right: 1rem;
		}
	}
</style>
