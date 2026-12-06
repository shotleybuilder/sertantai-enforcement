<script lang="ts">
	import { routeParams } from '$lib/navigation/params';
	import { browser } from '$app/env';
	import {
		useReleaseQuery,
		useReleaseActionMutation,
		availableActions,
		changedFields,
		type ReleaseAction,
		type CheckResult,
		type SampleEntry
	} from '$lib/admin/query/releases';

	const params = routeParams();

	$: id = $params.id ?? '';
	$: releaseQuery = browser && id ? useReleaseQuery(id) : null;
	const actionMutation = browser ? useReleaseActionMutation() : null;

	$: release = $releaseQuery?.data;
	$: actions = release ? availableActions(release.status) : [];
	$: tables = release ? Object.keys(release.sample) : [];
	$: if (tables.length && !tables.includes(activeTable)) activeTable = tables[0];

	let activeTable = 'cases';
	let showUnchanged = false;
	let done = '';

	const actionLabel: Record<ReleaseAction, string> = {
		checks: 'Run the checks',
		approve: 'Approve and publish',
		reject: 'Reject',
		rollback: 'Roll back'
	};

	const confirmText: Record<ReleaseAction, string | null> = {
		checks: null,
		approve: 'Publish this release into the published copy?',
		reject: 'Reject this release? It will not be published.',
		rollback: 'Roll this release back? Its rows go back to what they were, and are held.'
	};

	const resultClass: Record<CheckResult, string> = {
		pass: 'bg-green-100 text-green-800',
		warn: 'bg-yellow-100 text-yellow-800',
		fail: 'bg-red-100 text-red-800'
	};

	const label = (s: string) => s.replace(/_/g, ' ');
	const when = (iso: string | null) => (iso ? new Date(iso).toLocaleString('en-GB') : '—');
	const show = (v: unknown) =>
		v === null || v === undefined ? '—' : typeof v === 'object' ? JSON.stringify(v) : String(v);

	// Pending confirmation of a destructive action, shown inline (no browser dialog).
	let confirming: ReleaseAction | null = null;

	function run(action: ReleaseAction) {
		if (confirmText[action] && confirming !== action) {
			confirming = action;
			return;
		}
		confirming = null;
		done = '';
		$actionMutation?.mutate(
			{ id, action },
			{ onSuccess: () => (done = action === 'rollback' ? 'Rollback queued.' : '') }
		);
	}

	function visible(entries: SampleEntry[]) {
		return showUnchanged
			? entries
			: entries.filter((e) => e.op === 'delete' || !e.before || changedFields(e).length > 0);
	}

	function fieldsFor(entry: SampleEntry): string[] {
		const changed = changedFields(entry);
		return changed.length ? changed : Object.keys(entry.row).sort();
	}
</script>

<svelte:head>
	<title>Release | Admin</title>
</svelte:head>

<div class="min-h-screen bg-gray-50">
	<div class="bg-white shadow">
		<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
			<a href="/admin/releases" class="text-sm text-indigo-600 hover:underline">← Releases</a>
			<h1 class="mt-2 text-3xl font-bold text-gray-900">
				Release
				{#if release}<span class="text-lg font-normal text-gray-500">
						{label(release.status)}
					</span>{/if}
			</h1>
		</div>
	</div>

	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 space-y-8">
		{#if $releaseQuery?.isLoading}
			<p class="text-gray-500">Loading…</p>
		{:else if $releaseQuery?.isError}
			<div class="bg-red-50 border border-red-200 rounded-md p-4 text-sm text-red-800">
				{$releaseQuery.error.message}
			</div>
		{:else if release}
			<section class="bg-white shadow rounded-md p-4 grid grid-cols-2 md:grid-cols-4 gap-4 text-sm">
				<div>
					<div class="text-gray-500">Drafted</div>
					{when(release.inserted_at)} by {release.drafted_by_login ?? '—'}
				</div>
				<div>
					<div class="text-gray-500">Approved</div>
					{when(release.approved_at)}
					{release.approved_by_login ?? ''}
				</div>
				<div>
					<div class="text-gray-500">Published</div>
					{when(release.published_at)}
				</div>
				<div>
					<div class="text-gray-500">Rejected / rolled back</div>
					{when(release.rejected_at ?? release.rolled_back_at)}
					{release.rejected_by_login ?? release.rolled_back_by_login ?? ''}
				</div>
				{#if release.error}
					<div class="col-span-full text-red-700">Publish failed: {release.error}</div>
				{/if}
			</section>

			<section class="flex flex-wrap items-center gap-3">
				{#each actions as action}
					<button
						type="button"
						data-testid="action-{action}"
						class="px-4 py-2 rounded-md text-sm font-medium text-white disabled:opacity-50
							{action === 'reject' || action === 'rollback'
							? 'bg-red-600 hover:bg-red-700'
							: 'bg-indigo-600 hover:bg-indigo-700'}"
						disabled={$actionMutation?.isPending}
						on:click={() => run(action)}
					>
						{confirming === action ? `Confirm: ${actionLabel[action]}` : actionLabel[action]}
					</button>
				{/each}
				{#if confirming}
					<span class="text-sm text-gray-700">{confirmText[confirming]}</span>
					<button
						type="button"
						class="text-sm text-gray-500 hover:underline"
						on:click={() => (confirming = null)}
					>
						Cancel
					</button>
				{/if}
				{#if $actionMutation?.isPending}
					<span class="text-sm text-gray-500">Working… (the checks take about 30 s)</span>
				{/if}
				{#if done}<span class="text-sm text-green-700">{done}</span>{/if}
				{#if $actionMutation?.isError}
					<span class="text-sm text-red-700">{$actionMutation.error.message}</span>
				{/if}
			</section>

			{#if release.check_results}
				<section>
					<h2 class="text-lg font-semibold text-gray-900 mb-3">
						Checks {#if release.check_set_version}<span class="text-sm font-normal text-gray-500">
								(set v{release.check_set_version})
							</span>{/if}
					</h2>
					<div class="bg-white shadow rounded-md divide-y divide-gray-100">
						{#each Object.entries(release.check_results).sort() as [name, outcome] (name)}
							<details class="px-4 py-2">
								<summary class="cursor-pointer flex items-center gap-3">
									<span
										class="px-2 py-0.5 rounded text-xs font-medium {resultClass[outcome.result]}"
									>
										{outcome.result}
									</span>
									<span class="font-medium">{label(name)}</span>
								</summary>
								<pre class="mt-2 text-xs bg-gray-50 p-2 rounded overflow-x-auto">{JSON.stringify(
										outcome.detail,
										null,
										2
									)}</pre>
							</details>
						{/each}
					</div>
				</section>
			{/if}

			{#if release.counts}
				<section>
					<h2 class="text-lg font-semibold text-gray-900 mb-3">Items</h2>
					<div class="bg-white shadow rounded-md overflow-x-auto">
						<table class="min-w-full text-sm divide-y divide-gray-200">
							<thead class="bg-gray-50 text-left text-gray-500">
								<tr>
									<th class="px-4 py-2">Table</th><th class="px-4 py-2">Upserts</th><th
										class="px-4 py-2"
									>
										Deletes
									</th>
								</tr>
							</thead>
							<tbody class="divide-y divide-gray-100">
								{#each Object.entries(release.counts) as [table, ops] (table)}
									<tr>
										<td class="px-4 py-2">{table}</td>
										<td class="px-4 py-2">{(ops.upsert ?? 0).toLocaleString('en-GB')}</td>
										<td class="px-4 py-2">{(ops.delete ?? 0).toLocaleString('en-GB')}</td>
									</tr>
								{/each}
							</tbody>
						</table>
					</div>
				</section>
			{/if}

			<section>
				<div class="flex items-center justify-between mb-3">
					<h2 class="text-lg font-semibold text-gray-900">Sample</h2>
					<label class="text-sm text-gray-600 flex items-center gap-2">
						<input type="checkbox" bind:checked={showUnchanged} /> Show rows with no field change
					</label>
				</div>
				<p class="text-sm text-gray-500 mb-3">
					Up to 50 items per table, the same ones each time, beside the published row each one
					replaces.
				</p>
				<div class="border-b border-gray-200 mb-4 flex gap-4">
					{#each tables as table}
						<button
							type="button"
							class="py-2 text-sm border-b-2 {activeTable === table
								? 'border-indigo-600 text-indigo-700'
								: 'border-transparent text-gray-500'}"
							on:click={() => (activeTable = table)}
						>
							{table} ({release.sample[table].length})
						</button>
					{/each}
				</div>

				{#each visible(release.sample[activeTable] ?? []) as entry (entry.row_id)}
					<div class="bg-white shadow rounded-md mb-3 p-3 text-sm">
						<div class="flex items-center gap-2 mb-2">
							<span
								class="px-2 py-0.5 rounded text-xs font-medium
								{entry.op === 'delete'
									? 'bg-red-100 text-red-800'
									: entry.before
										? 'bg-yellow-100 text-yellow-800'
										: 'bg-green-100 text-green-800'}"
							>
								{entry.op === 'delete' ? 'delete' : entry.before ? 'change' : 'new'}
							</span>
							<span class="font-mono text-xs text-gray-500">{entry.row_id}</span>
						</div>
						<table class="w-full text-xs">
							<tbody>
								{#each fieldsFor(entry) as field}
									<tr class="align-top">
										<td class="pr-3 py-0.5 text-gray-500 w-48">{field}</td>
										{#if entry.before}
											<td class="pr-3 py-0.5 text-red-700 line-through break-all">
												{show(entry.before[field])}
											</td>
										{/if}
										<td class="py-0.5 break-all">{show(entry.row[field])}</td>
									</tr>
								{/each}
							</tbody>
						</table>
					</div>
				{:else}
					<p class="text-gray-500 text-sm">No items to show for {activeTable}.</p>
				{/each}
			</section>
		{/if}
	</div>
</div>
