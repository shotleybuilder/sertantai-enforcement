<script lang="ts">
	// Agency Performance Report: cases, fines and notices per regulator.
	// The cases come from the cases table (as /reports); the notice counts
	// from one `/api/notices?agency=` request per agency, which over all time
	// answers with the count alone past the cap (session
	// 2026-12-25-reports-sectors-agencies).
	import { onMount } from 'svelte';
	import type { Agency, Case } from '$lib/db/schema';
	import { loadAgencies } from '$lib/data/agencies';
	import { getJson } from '$lib/data/http';
	import { noticesPath } from '$lib/data/notices';
	import { fetchAllCases } from '$lib/query/cases';
	import { formatCurrency } from '$lib/reports/aggregations';
	import { agencyStats, agencyCsv } from '$lib/reports/agency-analytics';

	let loading = true;
	let loadError: string | null = null;
	let agencies: Agency[] = [];
	let cases: Case[] = [];
	let noticeCounts = new Map<string, number>();
	let pending = new Set<string>();

	// Svelte 4 syntax (legacy mode), like /reports/offenders: reactive statements, not runes.
	$: stats = agencyStats(agencies, cases, noticeCounts);
	$: totalCases = cases.length;
	$: totalFines = stats.reduce((sum, s) => sum + s.totalFines, 0);
	$: totalNotices = [...noticeCounts.values()].reduce((sum, n) => sum + n, 0);
	$: activeRegulators = stats.filter((s) => s.cases > 0 || (s.notices ?? 0) > 0).length;

	const count = (n: number) => n.toLocaleString('en-GB');

	async function loadNoticeCount(agencyId: string) {
		try {
			const answer = await getJson<{ count: number }>(noticesPath({ agencyId }));
			noticeCounts = new Map(noticeCounts).set(agencyId, answer.count);
		} finally {
			pending = new Set([...pending].filter((id) => id !== agencyId));
		}
	}

	onMount(async () => {
		try {
			[agencies, cases] = await Promise.all([loadAgencies(), fetchAllCases()]);
		} catch (error) {
			loadError = error instanceof Error ? error.message : String(error);
			loading = false;
			return;
		}
		loading = false;
		pending = new Set(agencies.map((a) => a.id));
		// A failed count stays unknown ("—"); it never fails the page.
		await Promise.allSettled(agencies.map((a) => loadNoticeCount(a.id)));
	});

	function exportCsv() {
		const today = new Date().toISOString().slice(0, 10);
		const blob = new Blob([agencyCsv(stats, today)], { type: 'text/csv;charset=utf-8' });
		const url = URL.createObjectURL(blob);
		const link = document.createElement('a');
		link.href = url;
		link.download = `agency_performance_${today}.csv`;
		link.click();
		URL.revokeObjectURL(url);
	}
</script>

<svelte:head>
	<title>Agency Performance Report | EHS Enforcement Tracker</title>
	<meta
		name="description"
		content="Enforcement activity by UK regulator: cases, fines and notices for each agency"
	/>
</svelte:head>

<div class="py-8">
	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
		<!-- Header -->
		<div class="mb-8 flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
			<div>
				<a href="/reports" class="text-sm text-brand hover:text-brand-strong">← Back to reports</a>
				<h1 class="mt-2 text-3xl font-bold text-ink">Agency Performance Report</h1>
				<p class="mt-2 text-ink-soft">Cases, fines and notices for each regulator</p>
			</div>
			<button
				type="button"
				on:click={exportCsv}
				disabled={loading || stats.length === 0}
				class="inline-flex items-center rounded-md bg-brand px-4 py-2 text-sm font-medium text-on-solid shadow-sm hover:bg-brand-strong disabled:cursor-not-allowed disabled:opacity-50"
				data-testid="export-csv"
			>
				Export CSV
			</button>
		</div>

		{#if loading}
			<div class="flex items-center justify-center py-12">
				<div class="text-center">
					<div
						class="inline-block h-12 w-12 animate-spin rounded-full border-4 border-solid border-brand border-r-transparent"
					></div>
					<p class="mt-4 text-ink-soft">Loading agency data...</p>
				</div>
			</div>
		{:else if loadError}
			<div class="bg-danger-soft border border-danger-soft rounded-lg p-6">
				<h2 class="text-lg font-semibold text-danger-strong">Error Loading Data</h2>
				<p class="mt-2 text-danger">{loadError}</p>
			</div>
		{:else if stats.length === 0}
			<div class="bg-raised rounded-lg shadow p-6 text-ink-soft">No agencies found.</div>
		{:else}
			<!-- Summary Statistics -->
			<section class="bg-raised rounded-lg shadow p-6 mb-6" data-testid="summary-statistics">
				<h2 class="text-xl font-bold text-ink mb-4">Summary Statistics</h2>
				<dl class="grid grid-cols-1 gap-4 sm:grid-cols-4">
					<div>
						<dt class="text-sm text-muted">Cases</dt>
						<dd class="text-2xl font-semibold text-ink">{count(totalCases)}</dd>
					</div>
					<div>
						<dt class="text-sm text-muted">Total fines</dt>
						<dd class="text-2xl font-semibold text-ink">{formatCurrency(totalFines)}</dd>
					</div>
					<div>
						<dt class="text-sm text-muted">Notices</dt>
						<dd class="text-2xl font-semibold text-ink">
							{pending.size > 0 ? '…' : count(totalNotices)}
						</dd>
					</div>
					<div>
						<dt class="text-sm text-muted">Active regulators</dt>
						<dd class="text-2xl font-semibold text-ink">{activeRegulators} of {stats.length}</dd>
					</div>
				</dl>
			</section>

			<!-- By Regulator -->
			<section class="bg-raised rounded-lg shadow p-6" data-testid="agency-table">
				<h2 class="text-xl font-bold text-ink mb-4">By Regulator</h2>
				<div class="overflow-x-auto">
					<table class="min-w-full divide-y divide-line text-sm">
						<thead class="bg-surface">
							<tr>
								<th class="px-4 py-2 text-left font-medium text-muted">Regulator</th>
								<th class="px-4 py-2 text-right font-medium text-muted">Cases</th>
								<th class="px-4 py-2 text-right font-medium text-muted">Total fines</th>
								<th class="px-4 py-2 text-right font-medium text-muted">Average fine</th>
								<th class="px-4 py-2 text-right font-medium text-muted">Notices</th>
								<th class="px-4 py-2 text-right font-medium text-muted">% of cases</th>
							</tr>
						</thead>
						<tbody class="divide-y divide-line">
							{#each stats as stat (stat.id)}
								<tr>
									<td class="px-4 py-2 text-ink">{stat.name}</td>
									<td class="px-4 py-2 text-right text-ink-soft">{count(stat.cases)}</td>
									<td class="px-4 py-2 text-right font-medium text-ink">
										{formatCurrency(stat.totalFines)}
									</td>
									<td class="px-4 py-2 text-right text-ink-soft">{formatCurrency(stat.avgFine)}</td>
									<td class="px-4 py-2 text-right text-ink-soft">
										{stat.notices !== null ? count(stat.notices) : pending.has(stat.id) ? '…' : '—'}
									</td>
									<td class="px-4 py-2 text-right text-ink-soft">{stat.caseShare.toFixed(1)}%</td>
								</tr>
							{/each}
						</tbody>
					</table>
				</div>
			</section>
		{/if}
	</div>
</div>
