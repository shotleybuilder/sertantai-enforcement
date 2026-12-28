<script lang="ts">
	import PageShell from '$lib/sertantai/PageShell.svelte';
	import PageHeader from '$lib/sertantai/PageHeader.svelte';
	import { browser } from '$app/env';
	import { useDashboardStats } from '$lib/query/dashboard';
	import { regulatorRows, totals } from '$lib/dashboard/regulators';
	import RecentActivityTable from '$lib/components/RecentActivityTable.svelte';

	// The year's metrics row: the widest window for the recent activity list.
	// The totals and the regulator table are all time (session
	// 2026-12-28-tenant-dashboard-agencies): regulators publish offence dates,
	// which lag the hearing by years, so "recent" counts read as zeros.
	const dashboardStats = browser ? useDashboardStats('year') : null;

	$: data = $dashboardStats?.data;
	$: rows = regulatorRows(data?.agency_stats ?? []);
	$: fines = totals(rows).fines;
	$: recentActivity = data?.recent_activity ?? [];

	const gbp = (n: number) =>
		n.toLocaleString('en-GB', { style: 'currency', currency: 'GBP', maximumFractionDigits: 0 });
	const count = (n: number) => n.toLocaleString('en-GB');
	const day = (iso: string | null) =>
		iso
			? new Date(iso).toLocaleDateString('en-GB', {
					day: 'numeric',
					month: 'short',
					year: 'numeric'
				})
			: '—';

	const sections = [
		{
			href: '/cases',
			title: 'Cases',
			text: 'Prosecutions and convictions, with fines and costs.',
			cta: 'Browse cases'
		},
		{
			href: '/notices',
			title: 'Notices',
			text: 'Improvement, prohibition and other enforcement notices.',
			cta: 'Browse notices'
		},
		{
			href: '/offenders',
			title: 'Offenders',
			text: 'Companies and individuals, grouped across regulators.',
			cta: 'Browse offenders'
		},
		{
			href: '/legislation',
			title: 'Legislation',
			text: 'The Acts, Regulations and Orders the actions cite.',
			cta: 'Browse legislation'
		},
		{
			href: '/reports',
			title: 'Reports',
			text: 'Trends, agency performance and offender analytics.',
			cta: 'Open reports'
		},
		{
			href: '/offences',
			title: 'Offences',
			text: 'Each breach, with its legislation, fine and severity.',
			cta: 'Browse offences'
		}
	];
</script>

<svelte:head>
	<title>UK EHS Enforcement Dashboard</title>
	<meta
		name="description"
		content="UK Environmental, Health & Safety enforcement data - Cases, notices, and offender information"
	/>
</svelte:head>

<PageShell>
	<PageHeader
		title="UK EHS Enforcement Dashboard"
		subtitle="Environmental, Health & Safety enforcement data from UK regulatory agencies"
	/>

	{#if !browser || $dashboardStats?.isLoading}
		<div class="flex items-center justify-center py-12">
			<div class="animate-spin rounded-full h-12 w-12 border-b-2 border-brand"></div>
		</div>
	{:else if $dashboardStats?.isError}
		<div class="rounded-md bg-danger-soft p-4" role="alert">
			<h2 class="text-sm font-medium text-danger-strong">Error loading dashboard</h2>
			<p class="mt-2 text-sm text-danger-strong">{$dashboardStats.error.message}</p>
		</div>
	{:else if data}
		<!-- All-time totals -->
		<dl class="grid grid-cols-2 gap-4 lg:grid-cols-4 mb-8" data-testid="totals">
			<div class="bg-raised shadow rounded-lg p-5">
				<dt class="text-sm font-medium text-muted">Cases</dt>
				<dd class="mt-1 text-2xl font-semibold text-ink">{count(data.stats.total_cases)}</dd>
			</div>
			<div class="bg-raised shadow rounded-lg p-5">
				<dt class="text-sm font-medium text-muted">Notices</dt>
				<dd class="mt-1 text-2xl font-semibold text-ink">{count(data.stats.total_notices)}</dd>
			</div>
			<div class="bg-raised shadow rounded-lg p-5">
				<dt class="text-sm font-medium text-muted">Fines</dt>
				<dd class="mt-1 text-2xl font-semibold text-ink">{gbp(fines)}</dd>
			</div>
			<div class="bg-raised shadow rounded-lg p-5">
				<dt class="text-sm font-medium text-muted">Regulators</dt>
				<dd class="mt-1 text-2xl font-semibold text-ink">{rows.length}</dd>
			</div>
		</dl>

		<!-- By regulator: the coarse filter -->
		<section class="bg-raised shadow rounded-lg mb-8" aria-labelledby="by-regulator">
			<div class="flex items-baseline justify-between gap-4 px-5 pt-5">
				<h2 id="by-regulator" class="text-lg font-medium text-ink">By regulator</h2>
				<a href="/agencies" class="text-sm text-brand hover:text-brand-strong">All agencies →</a>
			</div>
			<div class="overflow-x-auto p-5">
				<table class="min-w-full text-sm" data-testid="regulators">
					<thead>
						<tr class="text-left text-muted">
							<th scope="col" class="py-2 pr-4 font-medium">Regulator</th>
							<th scope="col" class="py-2 pr-4 font-medium text-right">Cases</th>
							<th scope="col" class="py-2 pr-4 font-medium text-right">Notices</th>
							<th scope="col" class="py-2 pr-4 font-medium">Newest case</th>
							<th scope="col" class="py-2 pr-4 font-medium">Newest notice</th>
							<th scope="col" class="py-2 font-medium"><span class="sr-only">Links</span></th>
						</tr>
					</thead>
					<tbody class="divide-y divide-line">
						{#each rows as row (row.code)}
							<tr>
								<th scope="row" class="py-2 pr-4 text-left font-medium text-ink">
									{row.name} <span class="text-muted">({row.code.toUpperCase()})</span>
								</th>
								<td class="py-2 pr-4 text-right tabular-nums">{count(row.cases)}</td>
								<td class="py-2 pr-4 text-right tabular-nums">{count(row.notices)}</td>
								<td class="py-2 pr-4 whitespace-nowrap">{day(row.latestCase)}</td>
								<td class="py-2 pr-4 whitespace-nowrap">{day(row.latestNotice)}</td>
								<td class="py-2 whitespace-nowrap">
									{#if row.cases > 0}
										<a
											href="/cases?agency={row.code}"
											class="text-brand hover:text-brand-strong mr-3"
										>
											Cases
										</a>
									{/if}
									{#if row.notices > 0}
										<a href="/notices?agency={row.code}" class="text-brand hover:text-brand-strong">
											Notices
										</a>
									{/if}
								</td>
							</tr>
						{:else}
							<tr><td colspan="6" class="py-4 text-muted">No records yet.</td></tr>
						{/each}
					</tbody>
				</table>
				<p class="mt-3 text-xs text-muted">
					Dates are the regulators' own: an offence date for most cases, so a case published this
					month can carry an offence date from years ago.
				</p>
			</div>
		</section>

		<!-- Sections -->
		<div class="grid grid-cols-1 gap-6 sm:grid-cols-2 lg:grid-cols-3 mb-8" data-testid="sections">
			{#each sections as s (s.href)}
				<div class="flex flex-col bg-raised shadow rounded-lg p-5">
					<h2 class="text-base font-medium text-ink">{s.title}</h2>
					<p class="mt-1 text-sm text-ink-soft">{s.text}</p>
					<div class="mt-auto pt-4">
						<a
							href={s.href}
							class="sx-btn sx-btn-primary block w-full px-4 py-2 text-center text-sm"
						>
							{s.cta} →
						</a>
					</div>
				</div>
			{/each}
		</div>

		<!-- Recent Activity -->
		<section class="bg-raised shadow sm:rounded-lg p-6" aria-labelledby="recent-activity">
			<h2 id="recent-activity" class="mb-4 text-lg font-medium text-ink">Recent Activity</h2>
			<RecentActivityTable data={recentActivity} />
		</section>
	{/if}
</PageShell>
