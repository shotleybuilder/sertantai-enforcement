<script lang="ts">
	import { browser } from '$app/environment';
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
		draft: 'bg-gray-100 text-gray-800',
		checking: 'bg-blue-100 text-blue-800',
		checks_failed: 'bg-red-100 text-red-800',
		awaiting_approval: 'bg-yellow-100 text-yellow-800',
		approved: 'bg-blue-100 text-blue-800',
		rejected: 'bg-gray-100 text-gray-600',
		publishing: 'bg-blue-100 text-blue-800',
		published: 'bg-green-100 text-green-800',
		failed: 'bg-red-100 text-red-800',
		rolled_back: 'bg-purple-100 text-purple-800'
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

<div class="min-h-screen bg-gray-50">
	<div class="bg-white shadow">
		<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6 flex items-center justify-between">
			<div>
				<h1 class="text-3xl font-bold text-gray-900">Releases</h1>
				<p class="mt-1 text-sm text-gray-500">
					Copy the working data into the published copy: draft, check, approve, publish.
				</p>
			</div>
			<button
				type="button"
				data-testid="draft-release"
				class="bg-indigo-600 hover:bg-indigo-700 disabled:opacity-50 text-white px-4 py-2 rounded-md text-sm font-medium"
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
			<div class="bg-red-50 border border-red-200 rounded-md p-4 text-sm text-red-800">
				{$draftMutation.error.message}
			</div>
		{/if}

		<section>
			<h2 class="text-lg font-semibold text-gray-900 mb-3">History</h2>
			{#if $releasesQuery?.isLoading}
				<p class="text-gray-500">Loading…</p>
			{:else if $releasesQuery?.isError}
				<div class="bg-red-50 border border-red-200 rounded-md p-4 text-sm text-red-800">
					{$releasesQuery.error.message}
				</div>
			{:else if releases.length === 0}
				<p class="text-gray-500">No releases yet.</p>
			{:else}
				<div class="bg-white shadow rounded-md overflow-x-auto">
					<table class="min-w-full divide-y divide-gray-200 text-sm">
						<thead class="bg-gray-50 text-left text-gray-500">
							<tr>
								<th class="px-4 py-2">Drafted</th>
								<th class="px-4 py-2">Status</th>
								<th class="px-4 py-2">Items</th>
								<th class="px-4 py-2">By</th>
								<th class="px-4 py-2">Approved</th>
								<th class="px-4 py-2">Published</th>
							</tr>
						</thead>
						<tbody class="divide-y divide-gray-100">
							{#each releases as release (release.id)}
								<tr class="hover:bg-gray-50">
									<td class="px-4 py-2">
										<a class="text-indigo-600 hover:underline" href="/admin/releases/{release.id}">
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
			<h2 class="text-lg font-semibold text-gray-900 mb-1">Holds</h2>
			<p class="text-sm text-gray-500 mb-3">
				Rows a rollback took out. They stay out of releases until cleared.
			</p>
			{#if $clearMutation?.isError}
				<div class="bg-red-50 border border-red-200 rounded-md p-4 mb-3 text-sm text-red-800">
					{$clearMutation.error.message}
				</div>
			{/if}
			{#if holds.length === 0}
				<p class="text-gray-500">No active holds.</p>
			{:else}
				<div class="bg-white shadow rounded-md overflow-x-auto">
					<table class="min-w-full divide-y divide-gray-200 text-sm">
						<thead class="bg-gray-50 text-left text-gray-500">
							<tr>
								<th class="px-4 py-2">Table</th>
								<th class="px-4 py-2">Row</th>
								<th class="px-4 py-2">Since</th>
								<th class="px-4 py-2"></th>
							</tr>
						</thead>
						<tbody class="divide-y divide-gray-100">
							{#each holds as hold (hold.id)}
								<tr>
									<td class="px-4 py-2">{hold.source_table}</td>
									<td class="px-4 py-2 font-mono text-xs">{hold.row_id}</td>
									<td class="px-4 py-2">{when(hold.inserted_at)}</td>
									<td class="px-4 py-2 text-right">
										<button
											type="button"
											class="text-indigo-600 hover:underline disabled:opacity-50"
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
