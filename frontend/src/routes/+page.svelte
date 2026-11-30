<script lang="ts">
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
		{ href: '/data', text: 'All enforcement data', description: 'Cases and notices together' }
	];
</script>

<PageMeta path="/" />

<div class="min-h-screen bg-gradient-to-br from-gray-50 to-gray-100 flex flex-col">
	<!-- Header -->
	<header class="w-full px-6 py-4 bg-white border-b border-gray-200">
		<div class="container mx-auto flex items-center justify-between">
			<div class="flex items-center space-x-3">
				<div class="w-10 h-10 bg-indigo-600 rounded-lg flex items-center justify-center">
					<svg class="w-6 h-6 text-white" fill="none" stroke="currentColor" viewBox="0 0 24 24">
						<path
							stroke-linecap="round"
							stroke-linejoin="round"
							stroke-width="2"
							d="M9 12l2 2 4-4m5.618-4.016A11.955 11.955 0 0112 2.944a11.955 11.955 0 01-8.618 3.04A12.02 12.02 0 003 9c0 5.591 3.824 10.29 9 11.622 5.176-1.332 9-6.03 9-11.622 0-1.042-.133-2.052-.382-3.016z"
						/>
					</svg>
				</div>
				<div>
					<h1 class="text-xl font-bold text-gray-900">Sertantai Enforcement</h1>
					<p class="text-xs text-gray-500">UK Environmental, Health & Safety Data</p>
				</div>
			</div>
			<nav class="flex items-center space-x-4">
				<a href="/dashboard" class="text-sm text-gray-600 hover:text-gray-900 transition-colors"
					>Dashboard</a
				>
				<a href="/data" class="text-sm text-gray-600 hover:text-gray-900 transition-colors"
					>Browse Data</a
				>
			</nav>
		</div>
	</header>

	<!-- Main Content - Centered Prompt Interface -->
	<main class="flex-1 flex flex-col items-center justify-center px-4 py-12">
		<div class="w-full max-w-3xl space-y-8">
			<!-- Hero Section -->
			<div class="text-center space-y-4">
				<h2 class="text-4xl font-bold text-gray-900 sm:text-5xl">
					UK enforcement data<br />in one place
				</h2>
				<p class="text-lg text-gray-600 max-w-2xl mx-auto">
					Browse, filter and sort UK enforcement cases and notices from the regulators. Sign in with
					your Sertantai account to open the data.
				</p>
			</div>

			<!-- Entry points -->
			<div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
				{#each entryPoints as entry}
					<a
						href={entry.href}
						class="group text-left p-4 bg-white border border-gray-200 rounded-lg hover:border-indigo-300 hover:shadow-md transition-all"
					>
						<p
							class="text-sm font-medium text-gray-900 group-hover:text-indigo-600 transition-colors"
						>
							{entry.text}
						</p>
						<p class="text-xs text-gray-500 mt-1">{entry.description}</p>
					</a>
				{/each}
			</div>

			<!-- Feature Highlights -->
			<div class="mt-12 grid grid-cols-1 sm:grid-cols-3 gap-6 text-center">
				<div class="space-y-2">
					<div class="inline-flex items-center justify-center w-12 h-12 bg-indigo-100 rounded-lg">
						<svg
							class="w-6 h-6 text-indigo-600"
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
					<h4 class="font-semibold text-gray-900">Fast Filtering</h4>
					<p class="text-sm text-gray-600">Filter, sort and save views across every column</p>
				</div>
				<div class="space-y-2">
					<div class="inline-flex items-center justify-center w-12 h-12 bg-green-100 rounded-lg">
						<svg
							class="w-6 h-6 text-green-600"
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
					<h4 class="font-semibold text-gray-900">Comprehensive Data</h4>
					<p class="text-sm text-gray-600">45,000+ cases and notices from UK regulators</p>
				</div>
				<div class="space-y-2">
					<div class="inline-flex items-center justify-center w-12 h-12 bg-purple-100 rounded-lg">
						<svg
							class="w-6 h-6 text-purple-600"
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
					<h4 class="font-semibold text-gray-900">Flexible Views</h4>
					<p class="text-sm text-gray-600">Filter, sort, and group data exactly how you need</p>
				</div>
			</div>
		</div>
	</main>

	<!-- Footer -->
	<footer class="w-full px-6 py-6 bg-white border-t border-gray-200">
		<div class="container mx-auto text-center text-sm text-gray-600">
			<p>Data sourced from HSE, Environment Agency, SEPA, and Natural Resources Wales</p>
			<p class="mt-2">
				&copy; {new Date().getFullYear()} Spongl Ltd. Sertantai is run by Spongl Ltd, a not-for-profit.
				<a href="/about" class="hover:text-gray-900 underline">About</a> ·
				<a href="/privacy" class="hover:text-gray-900 underline">Privacy</a> ·
				<a href="/terms" class="hover:text-gray-900 underline">Terms</a> ·
				<a href="/contact" class="hover:text-gray-900 underline">Contact</a>
			</p>
		</div>
	</footer>
</div>
