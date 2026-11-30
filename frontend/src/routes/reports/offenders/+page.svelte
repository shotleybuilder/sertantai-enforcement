<script lang="ts">
	// Offender Analytics Report. Ported from the retired Phoenix LiveView
	// ReportsLive.Offenders (session 2026-11-28-retire-legacy-liveviews).
	import { onMount } from 'svelte';
	import { initOffendersSync, cachedOffenders } from '$lib/electric/sync-offenders';
	import { checkElectricHealth } from '$lib/electric/sync';
	import { formatCurrency, formatNumber } from '$lib/reports/aggregations';
	import {
		industryStats,
		topOffenders,
		repeatOffenderPercentage,
		isRepeatOffender,
		analyticsCsv,
		REPEAT_THRESHOLD
	} from '$lib/reports/offender-analytics';

	let loading = true;
	let offline = false;
	let loadError: string | null = null;

	// Svelte 4 (the installed version, 4.2.20): reactive statements, not runes.
	$: offenders = $cachedOffenders;
	$: industries = industryStats(offenders);
	$: top = topOffenders(offenders, 10);
	$: repeatPercentage = repeatOffenderPercentage(offenders);
	$: repeatCount = offenders.filter(isRepeatOffender).length;
	$: totalFines = industries.reduce((sum, s) => sum + s.totalFines, 0);

	onMount(async () => {
		try {
			if (!(await checkElectricHealth())) {
				offline = true;
				return;
			}
			await initOffendersSync();
		} catch (err) {
			loadError = err instanceof Error ? err.message : String(err);
		} finally {
			loading = false;
		}
	});

	function exportCsv() {
		const today = new Date().toISOString().slice(0, 10);
		const blob = new Blob([analyticsCsv(offenders, today)], { type: 'text/csv;charset=utf-8' });
		const url = URL.createObjectURL(blob);
		const link = document.createElement('a');
		link.href = url;
		link.download = `offender_analytics_${today}.csv`;
		link.click();
		URL.revokeObjectURL(url);
	}
</script>

<svelte:head>
	<title>Offender Analytics Report | EHS Enforcement Tracker</title>
	<meta
		name="description"
		content="Offender analytics for UK health, safety, and environmental enforcement: industries, top offenders by fines, and repeat offenders"
	/>
</svelte:head>

<div class="min-h-screen bg-gray-50 py-8">
	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
		<!-- Header -->
		<div class="mb-8 flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
			<div>
				<a href="/reports" class="text-sm text-blue-600 hover:text-blue-800">← Back to reports</a>
				<h1 class="mt-2 text-3xl font-bold text-gray-900">Offender Analytics Report</h1>
				<p class="mt-2 text-gray-600">
					Industries, top offenders by fines, and repeat offenders across all agencies
				</p>
			</div>
			<button
				type="button"
				on:click={exportCsv}
				disabled={loading || offenders.length === 0}
				class="inline-flex items-center rounded-md bg-blue-600 px-4 py-2 text-sm font-medium text-white shadow-sm hover:bg-blue-700 disabled:cursor-not-allowed disabled:opacity-50"
				data-testid="export-csv"
			>
				Export CSV
			</button>
		</div>

		{#if loading}
			<div class="flex items-center justify-center py-12">
				<div class="text-center">
					<div
						class="inline-block h-12 w-12 animate-spin rounded-full border-4 border-solid border-blue-600 border-r-transparent"
					></div>
					<p class="mt-4 text-gray-600">Loading offender data...</p>
				</div>
			</div>
		{:else if loadError}
			<div class="bg-red-50 border border-red-200 rounded-lg p-6">
				<h2 class="text-lg font-semibold text-red-800">Error Loading Data</h2>
				<p class="mt-2 text-red-600">{loadError}</p>
			</div>
		{:else if offline && offenders.length === 0}
			<div class="bg-yellow-50 border border-yellow-200 rounded-lg p-6">
				<h2 class="text-lg font-semibold text-yellow-800">Data Unavailable</h2>
				<p class="mt-2 text-yellow-700">
					The sync service can't be reached, so offender data can't be loaded right now.
				</p>
			</div>
		{:else if offenders.length === 0}
			<div class="bg-white rounded-lg shadow p-6 text-gray-600">No offenders found.</div>
		{:else}
			<!-- Industry Analysis -->
			<section class="bg-white rounded-lg shadow p-6 mb-6" data-testid="industry-analysis">
				<h2 class="text-xl font-bold text-gray-900 mb-4">Industry Analysis</h2>
				<div class="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3">
					{#each industries as stat (stat.industry)}
						<div class="rounded-lg border border-gray-200 p-4">
							<h3 class="text-sm font-medium text-gray-900">{stat.industry}</h3>
							<dl class="mt-2 space-y-1 text-sm text-gray-600">
								<div class="flex justify-between">
									<dt>Offenders</dt>
									<dd class="font-medium text-gray-900">{formatNumber(stat.count)}</dd>
								</div>
								<div class="flex justify-between">
									<dt>Total fines</dt>
									<dd class="font-medium text-gray-900">{formatCurrency(stat.totalFines)}</dd>
								</div>
								<div class="flex justify-between">
									<dt>Average fine</dt>
									<dd class="font-medium text-gray-900">{formatCurrency(stat.avgFines)}</dd>
								</div>
							</dl>
						</div>
					{/each}
				</div>
			</section>

			<!-- Top Offenders -->
			<section class="bg-white rounded-lg shadow p-6 mb-6" data-testid="top-offenders">
				<h2 class="text-xl font-bold text-gray-900 mb-4">Top Offenders</h2>
				<div class="overflow-x-auto">
					<table class="min-w-full divide-y divide-gray-200 text-sm">
						<thead class="bg-gray-50">
							<tr>
								<th class="px-4 py-2 text-left font-medium text-gray-500">#</th>
								<th class="px-4 py-2 text-left font-medium text-gray-500">Offender</th>
								<th class="px-4 py-2 text-left font-medium text-gray-500">Industry</th>
								<th class="px-4 py-2 text-right font-medium text-gray-500">Total fines</th>
								<th class="px-4 py-2 text-right font-medium text-gray-500">Cases</th>
								<th class="px-4 py-2 text-right font-medium text-gray-500">Notices</th>
							</tr>
						</thead>
						<tbody class="divide-y divide-gray-200">
							{#each top as offender, i (offender.id)}
								<tr>
									<td class="px-4 py-2 text-gray-500">{i + 1}</td>
									<td class="px-4 py-2">
										<a href="/offenders" class="text-blue-600 hover:text-blue-800"
											>{offender.name}</a
										>
									</td>
									<td class="px-4 py-2 text-gray-600">{offender.industry ?? 'Unknown'}</td>
									<td class="px-4 py-2 text-right font-medium text-gray-900">
										{formatCurrency(Number(offender.total_fines) || 0)}
									</td>
									<td class="px-4 py-2 text-right text-gray-600">{offender.total_cases ?? 0}</td>
									<td class="px-4 py-2 text-right text-gray-600">{offender.total_notices ?? 0}</td>
								</tr>
							{/each}
						</tbody>
					</table>
				</div>
			</section>

			<!-- Repeat Offenders -->
			<section class="bg-white rounded-lg shadow p-6 mb-6" data-testid="repeat-offenders">
				<h2 class="text-xl font-bold text-gray-900 mb-4">Repeat Offenders</h2>
				<div class="flex items-baseline gap-3">
					<span class="text-4xl font-bold text-gray-900">{repeatPercentage}%</span>
					<span class="text-gray-600">
						of offenders ({formatNumber(repeatCount)} of {formatNumber(offenders.length)}) have more
						than {REPEAT_THRESHOLD} enforcement actions (cases plus notices)
					</span>
				</div>
				<div class="mt-4 h-3 w-full rounded-full bg-gray-200">
					<div class="h-3 rounded-full bg-blue-600" style="width: {repeatPercentage}%"></div>
				</div>
			</section>

			<!-- Summary Statistics -->
			<section class="bg-white rounded-lg shadow p-6" data-testid="summary-statistics">
				<h2 class="text-xl font-bold text-gray-900 mb-4">Summary Statistics</h2>
				<dl class="grid grid-cols-1 gap-4 sm:grid-cols-4">
					<div>
						<dt class="text-sm text-gray-500">Offenders</dt>
						<dd class="text-2xl font-semibold text-gray-900">{formatNumber(offenders.length)}</dd>
					</div>
					<div>
						<dt class="text-sm text-gray-500">Industries</dt>
						<dd class="text-2xl font-semibold text-gray-900">{industries.length}</dd>
					</div>
					<div>
						<dt class="text-sm text-gray-500">Total fines</dt>
						<dd class="text-2xl font-semibold text-gray-900">{formatCurrency(totalFines)}</dd>
					</div>
					<div>
						<dt class="text-sm text-gray-500">Repeat offenders</dt>
						<dd class="text-2xl font-semibold text-gray-900">{repeatPercentage}%</dd>
					</div>
				</dl>
			</section>
		{/if}
	</div>
</div>
