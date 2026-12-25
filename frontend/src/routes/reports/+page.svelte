<script lang="ts">
	import { browser } from '$app/env';
	import { goto } from '$app/navigation';
	import LineChart from '$lib/components/reports/charts/LineChart.svelte';
	import BarChart from '$lib/components/reports/charts/BarChart.svelte';
	import PieChart from '$lib/components/reports/charts/PieChart.svelte';
	import {
		groupCasesByTime,
		bucketByRange,
		calculateStats,
		topByFine,
		countByAgency,
		formatCurrency,
		formatNumber
	} from '$lib/reports/aggregations';
	import { onMount } from 'svelte';
	import { useCasesQuery } from '$lib/query/cases';
	import { offenders as offendersLoader } from '$lib/data/loaders';
	import { loadAgencies } from '$lib/data/agencies';
	import { agenciesStore } from '$lib/stores/agencies';
	import type { TimePeriod } from '$lib/reports/aggregations';
	import type { Case } from '$lib/db/schema';

	// Query cases data (only in browser, not SSR)
	const casesQuery = browser ? useCasesQuery() : null;

	// Case rows carry offender_id and agency_id; the charts and the agency filter
	// name them from the offenders and agencies tables (#49).
	const offenderRows = offendersLoader.rows;
	onMount(() => {
		loadAgencies().catch(() => {}); // its state carries the error; the names fall back
		offendersLoader.load();
	});
	let agencyNames = $derived(new Map($agenciesStore.map((a) => [a.id, a.name])));
	let offenderNames = $derived(new Map($offenderRows.map((o) => [o.id, o.name])));

	let cases: Case[] = $derived(casesQuery ? $casesQuery?.data || [] : []);
	let isLoading = $derived(casesQuery ? $casesQuery?.isLoading : true);
	let error = $derived(casesQuery ? $casesQuery?.error : null);

	// Filter state
	let period: TimePeriod = $state('month');
	let selectedAgency: string = $state('all');
	let selectedResult: string = $state('all');
	let dateRange = $state({ start: '', end: '' });

	// Filtered cases using $derived
	let filteredCases = $derived(
		cases.filter((c) => {
			if (selectedAgency !== 'all' && c.agency_id !== selectedAgency) return false;
			if (selectedResult !== 'all' && c.offence_result !== selectedResult) return false;
			if (
				dateRange.start &&
				c.offence_action_date !== null &&
				c.offence_action_date < dateRange.start
			)
				return false;
			if (dateRange.end && c.offence_action_date !== null && c.offence_action_date > dateRange.end)
				return false;
			return true;
		})
	);

	// Chart 1.1: Cases Over Time using $derived
	let casesOverTime = $derived(
		groupCasesByTime(filteredCases, 'offence_action_date', period).map((d) => ({
			date: d.date,
			value: d.count
		}))
	);

	// Chart 1.2: Top 10 Offenders by Fine Amount using $derived
	let topOffenders = $derived(topByFine(filteredCases, offenderNames));

	// Chart 1.3: Enforcement by Agency using $derived
	let byAgency = $derived(countByAgency(filteredCases, agencyNames));

	// Chart 1.4: Fine Distribution using $derived
	let fineDistribution = $derived(
		bucketByRange(filteredCases, 'offence_fine', [
			{ min: 0, max: 5000, label: '£0-5k' },
			{ min: 5000, max: 10000, label: '£5k-10k' },
			{ min: 10000, max: 25000, label: '£10k-25k' },
			{ min: 25000, max: 50000, label: '£25k-50k' },
			{ min: 50000, max: 100000, label: '£50k-100k' },
			{ min: 100000, max: Infinity, label: '£100k+' }
		]).map((d) => ({
			name: d.label,
			value: d.count
		}))
	);

	// Summary stats using $derived
	let stats = $derived(calculateStats(filteredCases, 'offence_fine'));

	// Handle chart click - drill down to cases
	function handleCasesOverTimeClick(params: any) {
		const month = params.name;
		goto(`/cases?date=${month}`);
	}

	function handleOffenderClick(_params: any) {
		// Would need offender ID here - for now just navigate to offenders
		goto(`/offenders`);
	}

	function handleAgencyClick(params: any) {
		// The chart shows names; the filter compares ids
		const agency = $agenciesStore.find((a) => a.name === params.name);
		if (agency) selectedAgency = agency.id;
	}

	// Export functionality
	function exportToPNG() {
		// TODO: Implement chart export
		alert('Export to PNG - Coming soon!');
	}

	function exportToCSV() {
		// TODO: Implement CSV export
		alert('Export to CSV - Coming soon!');
	}
</script>

<svelte:head>
	<title>Reports & Analytics | EHS Enforcement Tracker</title>
	<meta
		name="description"
		content="View enforcement trends, statistics, and analytics for UK health, safety, and environmental enforcement"
	/>
</svelte:head>

<div class="py-8">
	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
		<!-- Header -->
		<div class="mb-8">
			<h1 class="text-3xl font-bold text-ink">Enforcement Trends Dashboard</h1>
			<p class="mt-2 text-ink-soft">
				Comprehensive analytics and insights into UK enforcement activity
			</p>
		</div>

		{#if isLoading}
			<div class="flex items-center justify-center py-12">
				<div class="text-center">
					<div
						class="inline-block h-12 w-12 animate-spin rounded-full border-4 border-solid border-brand border-r-transparent"
					></div>
					<p class="mt-4 text-ink-soft">Loading enforcement data...</p>
				</div>
			</div>
		{:else if error}
			<div class="bg-danger-soft border border-danger-soft rounded-lg p-6">
				<h2 class="text-lg font-semibold text-danger-strong">Error Loading Data</h2>
				<p class="mt-2 text-danger">{error.message}</p>
			</div>
		{:else}
			<!-- Filter Panel -->
			<div class="bg-raised rounded-lg shadow p-6 mb-6">
				<div class="grid grid-cols-1 md:grid-cols-4 gap-4">
					<div>
						<label for="reports-period" class="block text-sm font-medium text-ink-soft mb-2">
							Time Period
						</label>
						<select
							id="reports-period"
							bind:value={period}
							class="w-full rounded-md border-line-strong shadow-sm focus:border-focus focus:ring-focus"
						>
							<option value="day">Daily</option>
							<option value="week">Weekly</option>
							<option value="month">Monthly</option>
							<option value="quarter">Quarterly</option>
							<option value="year">Yearly</option>
						</select>
					</div>

					<div>
						<label for="reports-agency" class="block text-sm font-medium text-ink-soft mb-2">
							Agency
						</label>
						<select
							id="reports-agency"
							bind:value={selectedAgency}
							class="w-full rounded-md border-line-strong shadow-sm focus:border-focus focus:ring-focus"
						>
							<option value="all">All Agencies</option>
							{#each $agenciesStore as agency (agency.id)}
								<option value={agency.id}>{agency.name}</option>
							{/each}
						</select>
					</div>

					<div>
						<label for="reports-result" class="block text-sm font-medium text-ink-soft mb-2">
							Result Type
						</label>
						<select
							id="reports-result"
							bind:value={selectedResult}
							class="w-full rounded-md border-line-strong shadow-sm focus:border-focus focus:ring-focus"
						>
							<option value="all">All Results</option>
							<option value="Conviction">Conviction</option>
							<option value="Not Guilty">Not Guilty</option>
							<option value="Withdrawn">Withdrawn</option>
						</select>
					</div>

					<div class="flex items-end">
						<button
							onclick={exportToPNG}
							class="mr-2 px-4 py-2 bg-brand text-on-solid rounded-md hover:bg-brand-strong transition"
						>
							Export PNG
						</button>
						<button
							onclick={exportToCSV}
							class="px-4 py-2 bg-ok text-on-solid rounded-md hover:bg-ok-strong transition"
						>
							Export CSV
						</button>
					</div>
				</div>
			</div>

			<!-- Summary Stats -->
			<div class="grid grid-cols-1 md:grid-cols-5 gap-6 mb-6">
				<div class="bg-raised rounded-lg shadow p-6">
					<div class="text-sm font-medium text-ink-soft">Total Cases</div>
					<div class="mt-2 text-3xl font-bold text-ink">
						{formatNumber(filteredCases.length)}
					</div>
				</div>

				<div class="bg-raised rounded-lg shadow p-6">
					<div class="text-sm font-medium text-ink-soft">Total Fines</div>
					<div class="mt-2 text-3xl font-bold text-ink">{formatCurrency(stats.sum)}</div>
				</div>

				<div class="bg-raised rounded-lg shadow p-6">
					<div class="text-sm font-medium text-ink-soft">Average Fine</div>
					<div class="mt-2 text-3xl font-bold text-ink">{formatCurrency(stats.mean)}</div>
				</div>

				<div class="bg-raised rounded-lg shadow p-6">
					<div class="text-sm font-medium text-ink-soft">Median Fine</div>
					<div class="mt-2 text-3xl font-bold text-ink">{formatCurrency(stats.median)}</div>
				</div>

				<div class="bg-raised rounded-lg shadow p-6">
					<div class="text-sm font-medium text-ink-soft">Max Fine</div>
					<div class="mt-2 text-3xl font-bold text-ink">{formatCurrency(stats.max)}</div>
				</div>
			</div>

			<!-- Charts Grid -->
			<div class="space-y-6">
				<!-- Chart 1.1: Cases Over Time -->
				<div class="bg-raised rounded-lg shadow p-6">
					<LineChart
						title="Cases Over Time"
						data={casesOverTime}
						height="400px"
						onChartClick={handleCasesOverTimeClick}
					/>
				</div>

				<!-- Charts 1.2 & 1.3: Side by Side -->
				<div class="grid grid-cols-1 lg:grid-cols-2 gap-6">
					<div class="bg-raised rounded-lg shadow p-6">
						<BarChart
							title="Top 10 Offenders by Total Fines"
							data={topOffenders}
							height="400px"
							horizontal={true}
							onChartClick={handleOffenderClick}
							seriesName="Total Fines (£)"
						/>
					</div>

					<div class="bg-raised rounded-lg shadow p-6">
						<PieChart
							title="Enforcement by Agency"
							data={byAgency}
							height="400px"
							onChartClick={handleAgencyClick}
						/>
					</div>
				</div>

				<!-- Chart 1.4: Fine Distribution -->
				<div class="bg-raised rounded-lg shadow p-6">
					<BarChart
						title="Fine Distribution"
						data={fineDistribution}
						height="400px"
						seriesName="Number of Cases"
					/>
				</div>
			</div>

			<!-- Additional Reports Links -->
			<div class="mt-8 bg-raised rounded-lg shadow p-6">
				<h2 class="text-xl font-bold text-ink mb-4">Specialized Reports</h2>
				<div class="grid grid-cols-1 md:grid-cols-3 gap-4">
					<a
						href="/reports/offenders"
						class="p-4 border border-line rounded-lg hover:bg-sunken transition"
					>
						<h3 class="font-semibold text-ink">Offenders Report</h3>
						<p class="text-sm text-ink-soft mt-1">
							Repeat offenders, sectors, and geographic analysis
						</p>
					</a>

					<a
						href="/reports/sectors"
						class="p-4 border border-line rounded-lg hover:bg-sunken transition"
					>
						<h3 class="font-semibold text-ink">Sector Analysis</h3>
						<p class="text-sm text-ink-soft mt-1">Enforcement patterns by industry sector</p>
					</a>

					<a
						href="/reports/agencies"
						class="p-4 border border-line rounded-lg hover:bg-sunken transition"
					>
						<h3 class="font-semibold text-ink">Agency Performance</h3>
						<p class="text-sm text-ink-soft mt-1">Enforcement activity by regulator</p>
					</a>
				</div>
			</div>
		{/if}
	</div>
</div>
