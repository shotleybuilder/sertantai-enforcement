<script lang="ts">
	import { browser } from '$app/env';
	import {
		useReleasesQuery,
		useHoldsQuery,
		useDraftMutation,
		useClearHoldMutation,
		type ReleaseStatus
	} from '$lib/admin/query/releases';

	const releasesQuery = browser ? useReleasesQuery() : null;
	const holdsQuery = browser ? useHoldsQuery() : null;
	const draftMutation = browser ? useDraftMutation() : null;
	const clearMutation = browser ? useClearHoldMutation() : null;

	$: releases = $releasesQuery?.data ?? [];
	$: holds = $holdsQuery?.data ?? [];
	$: open = releases.find(
		(r) => !['published', 'rejected', 'failed', 'rolled_back'].includes(r.status)
	);

	const statusClass: Record<ReleaseStatus, string> = {
		draft: 'bg-sunken text-ink',
		checking: 'bg-brand-soft text-brand-strong',
		checks_failed: 'bg-danger-soft text-danger-strong',
		awaiting_approval: 'bg-warn-soft text-warn-strong',
		approved: 'bg-brand-soft text-brand-strong',
		rejected: 'bg-sunken text-ink-soft',
		publishing: 'bg-brand-soft text-brand-strong',
		published: 'bg-ok-soft text-ok-strong',
		failed: 'bg-danger-soft text-danger-strong',
		rolled_back: 'bg-info-soft text-info-strong'
	};

	const label = (s: string) => s.replace(/_/g, ' ');
	const when = (iso: string | null) => (iso ? new Date(iso).toLocaleString('en-GB') : '—');

	function itemCount(counts: Record<string, Record<string, number>> | null): number {
		if (!counts) return 0;
		return Object.values(counts).reduce(
			(sum, ops) => sum + Object.values(ops).reduce((a, b) => a + b, 0),
			0
		);
	}

	function draft() {
		$draftMutation?.mutate();
	}
</script>

<svelte:head>
	<title>Releases | Admin</title>
</svelte:head>

<div class="min-h-screen bg-surface">
	<div class="bg-raised shadow">
		<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 flex items-center justify-between">
			<div>
				<h1 class="text-3xl font-bold text-ink">Releases</h1>
				<p class="mt-1 text-sm text-muted">
					Copy the working data into the published copy: draft, check, approve, publish.
				</p>
			</div>
			<button
				type="button"
				data-testid="draft-release"
				class="bg-brand hover:bg-brand-strong disabled:opacity-50 text-on-solid px-4 py-2 rounded-md text-sm font-medium"
				disabled={!!open || $draftMutation?.isPending}
				title={open ? 'A release is still open' : ''}
				on:click={draft}
			>
				{$draftMutation?.isPending ? 'Drafting… (about 30 s)' : 'Draft a release'}
			</button>
		</div>
	</div>

	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 space-y-8">
		{#if $draftMutation?.isError}
			<div
				class="bg-danger-soft border border-danger-soft rounded-md p-4 text-sm text-danger-strong"
			>
				{$draftMutation.error.message}
			</div>
		{/if}

		<section>
			<h2 class="text-lg font-semibold text-ink mb-3">History</h2>
			{#if $releasesQuery?.isLoading}
				<p class="text-muted">Loading…</p>
			{:else if $releasesQuery?.isError}
				<div
					class="bg-danger-soft border border-danger-soft rounded-md p-4 text-sm text-danger-strong"
				>
					{$releasesQuery.error.message}
				</div>
			{:else if releases.length === 0}
				<p class="text-muted">No releases yet.</p>
			{:else}
				<div class="bg-raised shadow rounded-md overflow-x-auto">
					<table class="min-w-full divide-y divide-line text-sm">
						<thead class="bg-surface text-left text-muted">
							<tr>
								<th class="px-4 py-2">Drafted</th>
								<th class="px-4 py-2">Status</th>
								<th class="px-4 py-2">Items</th>
								<th class="px-4 py-2">By</th>
								<th class="px-4 py-2">Approved</th>
								<th class="px-4 py-2">Published</th>
							</tr>
						</thead>
						<tbody class="divide-y divide-line">
							{#each releases as release (release.id)}
								<tr class="hover:bg-sunken">
									<td class="px-4 py-2">
										<a class="text-brand hover:underline" href="/admin/releases/{release.id}">
											{when(release.inserted_at)}
										</a>
									</td>
									<td class="px-4 py-2">
										<span
											class="px-2 py-0.5 rounded text-xs font-medium {statusClass[release.status]}"
										>
											{label(release.status)}
										</span>
									</td>
									<td class="px-4 py-2">{itemCount(release.counts).toLocaleString('en-GB')}</td>
									<td class="px-4 py-2">{release.drafted_by_login ?? '—'}</td>
									<td class="px-4 py-2">{release.approved_by_login ?? '—'}</td>
									<td class="px-4 py-2">{when(release.published_at)}</td>
								</tr>
							{/each}
						</tbody>
					</table>
				</div>
			{/if}
		</section>

		<section>
			<h2 class="text-lg font-semibold text-ink mb-1">Holds</h2>
			<p class="text-sm text-muted mb-3">
				Rows a rollback took out. They stay out of releases until cleared.
			</p>
			{#if $clearMutation?.isError}
				<div
					class="bg-danger-soft border border-danger-soft rounded-md p-4 mb-3 text-sm text-danger-strong"
				>
					{$clearMutation.error.message}
				</div>
			{/if}
			{#if holds.length === 0}
				<p class="text-muted">No active holds.</p>
			{:else}
				<div class="bg-raised shadow rounded-md overflow-x-auto">
					<table class="min-w-full divide-y divide-line text-sm">
						<thead class="bg-surface text-left text-muted">
							<tr>
								<th class="px-4 py-2">Table</th>
								<th class="px-4 py-2">Row</th>
								<th class="px-4 py-2">Since</th>
								<th class="px-4 py-2"></th>
							</tr>
						</thead>
						<tbody class="divide-y divide-line">
							{#each holds as hold (hold.id)}
								<tr>
									<td class="px-4 py-2">{hold.source_table}</td>
									<td class="px-4 py-2 font-mono text-xs">{hold.row_id}</td>
									<td class="px-4 py-2">{when(hold.inserted_at)}</td>
									<td class="px-4 py-2 text-right">
										<button
											type="button"
											class="text-brand hover:underline disabled:opacity-50"
											disabled={$clearMutation?.isPending}
											on:click={() => $clearMutation?.mutate(hold.id)}
										>
											Clear
										</button>
									</td>
								</tr>
							{/each}
						</tbody>
					</table>
				</div>
			{/if}
		</section>
	</div>
</div>
