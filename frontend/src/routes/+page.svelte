<script lang="ts">
	import PageShell from '$lib/sertantai/PageShell.svelte';
	import PageMeta from '$lib/components/PageMeta.svelte';

	// Natural-language search was retired in split step 7 (#15): the homepage
	// links into the data, which needs a hub sign-in.
	const entryPoints = [
		{ href: '/cases', text: 'Court cases', description: 'Prosecutions and their fines' },
		{
			href: '/notices',
			text: 'Enforcement notices',
			description: 'Improvement and prohibition notices'
		},
		{ href: '/offenders', text: 'Offenders', description: 'Organisations and their records' },
		{ href: '/legislation', text: 'Legislation', description: 'The Acts and Regulations breached' }
	];
</script>

<PageMeta path="/" />

<!-- Main Content - Centered Prompt Interface -->
<PageShell flush>
	<div class="flex flex-col items-center justify-center px-4 py-12">
		<div class="w-full max-w-3xl space-y-8">
			<!-- Hero Section -->
			<div class="text-center space-y-4">
				<h1 class="text-sm font-semibold uppercase tracking-wide text-accent-strong">
					Sertantai Enforcement
				</h1>
				<p class="text-4xl font-bold text-ink sm:text-5xl">
					UK enforcement data<br />in one place
				</p>
				<p class="text-lg text-ink-soft max-w-2xl mx-auto">
					Browse, filter and sort UK enforcement cases and notices from the regulators. Sign in with
					your Sertantai account to open the data.
				</p>
			</div>

			<!-- Entry points -->
			<div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
				{#each entryPoints as entry}
					<a
						href={entry.href}
						class="group text-left p-4 bg-raised border border-line rounded-lg hover:border-brand hover:shadow-md transition-all"
					>
						<p class="text-sm font-medium text-ink group-hover:text-brand transition-colors">
							{entry.text}
						</p>
						<p class="text-xs text-muted mt-1">{entry.description}</p>
					</a>
				{/each}
			</div>

			<!-- Feature Highlights -->
			<div class="mt-12 grid grid-cols-1 sm:grid-cols-3 gap-6 text-center">
				<div class="space-y-2">
					<div class="inline-flex items-center justify-center w-12 h-12 bg-brand-soft rounded-lg">
						<svg
							class="w-6 h-6 text-brand-strong"
							fill="none"
							stroke="currentColor"
							viewBox="0 0 24 24"
						>
							<path
								stroke-linecap="round"
								stroke-linejoin="round"
								stroke-width="2"
								d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z"
							/>
						</svg>
					</div>
					<h2 class="font-semibold text-ink">Fast Filtering</h2>
					<p class="text-sm text-ink-soft">Filter, sort and save views across every column</p>
				</div>
				<div class="space-y-2">
					<div class="inline-flex items-center justify-center w-12 h-12 bg-accent-soft rounded-lg">
						<svg
							class="w-6 h-6 text-accent-strong"
							fill="none"
							stroke="currentColor"
							viewBox="0 0 24 24"
						>
							<path
								stroke-linecap="round"
								stroke-linejoin="round"
								stroke-width="2"
								d="M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m0 0V5a2 2 0 012-2h2a2 2 0 012 2v14a2 2 0 01-2 2h-2a2 2 0 01-2-2z"
							/>
						</svg>
					</div>
					<h2 class="font-semibold text-ink">Comprehensive Data</h2>
					<p class="text-sm text-ink-soft">45,000+ cases and notices from UK regulators</p>
				</div>
				<div class="space-y-2">
					<div class="inline-flex items-center justify-center w-12 h-12 bg-info-soft rounded-lg">
						<svg
							class="w-6 h-6 text-info-strong"
							fill="none"
							stroke="currentColor"
							viewBox="0 0 24 24"
						>
							<path
								stroke-linecap="round"
								stroke-linejoin="round"
								stroke-width="2"
								d="M12 6V4m0 2a2 2 0 100 4m0-4a2 2 0 110 4m-6 8a2 2 0 100-4m0 4a2 2 0 110-4m0 4v2m0-6V4m6 6v10m6-2a2 2 0 100-4m0 4a2 2 0 110-4m0 4v2m0-6V4"
							/>
						</svg>
					</div>
					<h2 class="font-semibold text-ink">Flexible Views</h2>
					<p class="text-sm text-ink-soft">Filter, sort, and group data exactly how you need</p>
				</div>
			</div>

			<p class="text-center text-sm text-muted">
				Data sourced from HSE, the Environment Agency, SEPA and Natural Resources Wales.
			</p>
		</div>
	</div>
</PageShell>
