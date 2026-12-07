<script lang="ts">
	import { browser } from '$app/env';
	import {
		useDuplicatesQuery,
		useDeleteDuplicatesMutation,
		type DuplicateType,
		type CaseDuplicate,
		type NoticeDuplicate,
		type OffenderDuplicate
	} from '$lib/admin/query/duplicates';

	// Active tab state
	let activeTab: DuplicateType = 'cases';

	// TanStack queries
	$: duplicatesQuery = browser ? useDuplicatesQuery(activeTab) : null;
	const deleteMutation = browser ? useDeleteDuplicatesMutation() : null;

	// Navigation and selection state
	let currentGroupIndex = 0;
	let selectedRecords = new Set<string>();

	// Current duplicate groups and group
	$: duplicateGroups = $duplicatesQuery?.data || [];
	$: currentGroup = duplicateGroups[currentGroupIndex] || [];
	$: totalGroups = duplicateGroups.length;

	// Reset selection and index when tab changes or data reloads
	$: if (activeTab || $duplicatesQuery?.data) {
		currentGroupIndex = 0;
		selectedRecords = new Set();
	}

	// Switch tab
	function switchTab(tab: DuplicateType) {
		activeTab = tab;
	}

	// Navigate between duplicate groups
	function navigateGroup(direction: 'prev' | 'next') {
		if (direction === 'prev') {
			currentGroupIndex = Math.max(0, currentGroupIndex - 1);
		} else {
			currentGroupIndex = Math.min(totalGroups - 1, currentGroupIndex + 1);
		}
		selectedRecords = new Set();
	}

	// Toggle record selection
	function toggleRecord(id: string) {
		const newSelected = new Set(selectedRecords);
		if (newSelected.has(id)) {
			newSelected.delete(id);
		} else {
			newSelected.add(id);
		}
		selectedRecords = newSelected;
	}

	// Delete selected records
	function handleDelete() {
		if (selectedRecords.size === 0) {
			alert('Please select at least one record to delete');
			return;
		}

		const count = selectedRecords.size;
		if (
			!confirm(
				`Are you sure you want to delete ${count} record${count > 1 ? 's' : ''}? This action cannot be undone.`
			)
		) {
			return;
		}

		$deleteMutation?.mutate({
			type: activeTab,
			ids: Array.from(selectedRecords)
		});
	}

	// Refresh duplicates
	function handleRefresh() {
		$duplicatesQuery?.refetch();
	}

	// Format date for display
	function formatDate(dateStr: string | null): string {
		if (!dateStr) return '—';
		const date = new Date(dateStr);
		return date.toLocaleDateString('en-GB', {
			year: 'numeric',
			month: 'short',
			day: 'numeric'
		});
	}
</script>

<div class="min-h-screen bg-surface">
	<!-- Header -->
	<div class="bg-raised shadow">
		<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
			<div class="py-6">
				<div class="flex items-center justify-between">
					<div>
						<h1 class="text-3xl font-bold text-ink">Duplicate Management</h1>
						<p class="mt-2 text-sm text-ink-soft">
							Detect and resolve duplicate records across the system
						</p>
					</div>

					<div class="flex space-x-3">
						<a
							href="/admin"
							class="inline-flex items-center px-4 py-2 border border-line-strong text-sm font-medium rounded-md text-ink-soft bg-raised hover:bg-sunken"
						>
							<svg class="h-4 w-4 mr-2" fill="none" stroke="currentColor" viewBox="0 0 24 24">
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M10 19l-7-7m0 0l7-7m-7 7h18"
								/>
							</svg>
							Back to Admin
						</a>

						<button
							on:click={handleRefresh}
							disabled={$duplicatesQuery?.isFetching}
							class="inline-flex items-center px-4 py-2 border border-line-strong text-sm font-medium rounded-md text-ink-soft bg-raised hover:bg-sunken disabled:opacity-50"
						>
							<svg class="h-4 w-4 mr-2" fill="none" stroke="currentColor" viewBox="0 0 24 24">
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M4 4v5h.582m15.356 2A8.001 8.001 0 004.582 9m0 0H9m11 11v-5h-.581m0 0a8.003 8.003 0 01-15.357-2m15.357 2H15"
								/>
							</svg>
							{$duplicatesQuery?.isFetching ? 'Refreshing...' : 'Refresh'}
						</button>
					</div>
				</div>
			</div>
		</div>
	</div>

	<!-- Main Content -->
	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8">
		<!-- Tabs -->
		<div class="border-b border-line mb-6">
			<nav class="-mb-px flex space-x-8">
				<button
					on:click={() => switchTab('cases')}
					class="py-4 px-1 border-b-2 font-medium text-sm {activeTab === 'cases'
						? 'border-brand text-brand'
						: 'border-transparent text-muted hover:text-ink-soft hover:border-line-strong'}"
				>
					Cases
					{#if activeTab === 'cases' && duplicateGroups.length > 0}
						<span class="ml-2 py-0.5 px-2 rounded-full text-xs bg-brand-soft text-brand-strong">
							{duplicateGroups.length}
						</span>
					{/if}
				</button>

				<button
					on:click={() => switchTab('notices')}
					class="py-4 px-1 border-b-2 font-medium text-sm {activeTab === 'notices'
						? 'border-brand text-brand'
						: 'border-transparent text-muted hover:text-ink-soft hover:border-line-strong'}"
				>
					Notices
					{#if activeTab === 'notices' && duplicateGroups.length > 0}
						<span class="ml-2 py-0.5 px-2 rounded-full text-xs bg-brand-soft text-brand-strong">
							{duplicateGroups.length}
						</span>
					{/if}
				</button>

				<button
					on:click={() => switchTab('offenders')}
					class="py-4 px-1 border-b-2 font-medium text-sm {activeTab === 'offenders'
						? 'border-brand text-brand'
						: 'border-transparent text-muted hover:text-ink-soft hover:border-line-strong'}"
				>
					Offenders
					{#if activeTab === 'offenders' && duplicateGroups.length > 0}
						<span class="ml-2 py-0.5 px-2 rounded-full text-xs bg-brand-soft text-brand-strong">
							{duplicateGroups.length}
						</span>
					{/if}
				</button>
			</nav>
		</div>

		<!-- Loading State -->
		{#if !duplicatesQuery || $duplicatesQuery?.isLoading}
			<div class="text-center py-12">
				<div class="inline-block animate-spin rounded-full h-8 w-8 border-b-2 border-brand"></div>
				<p class="mt-2 text-sm text-muted">Detecting duplicates...</p>
			</div>
		{:else if $duplicatesQuery?.isError}
			<!-- Error State -->
			<div class="bg-danger-soft border border-danger-soft rounded-md p-4">
				<div class="flex">
					<div class="flex-shrink-0">
						<svg class="h-5 w-5 text-danger" fill="none" stroke="currentColor" viewBox="0 0 24 24">
							<path
								stroke-linecap="round"
								stroke-linejoin="round"
								stroke-width="2"
								d="M12 8v4m0 4h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z"
							/>
						</svg>
					</div>
					<div class="ml-3">
						<h3 class="text-sm font-medium text-danger-strong">Error</h3>
						<p class="mt-2 text-sm text-danger-strong">
							{$duplicatesQuery?.error?.message || 'Failed to load duplicates'}
						</p>
					</div>
				</div>
			</div>
		{:else if totalGroups === 0}
			<!-- No Duplicates Found -->
			<div class="text-center py-12 bg-raised rounded-lg shadow">
				<svg
					class="mx-auto h-12 w-12 text-ok"
					fill="none"
					stroke="currentColor"
					viewBox="0 0 24 24"
				>
					<path
						stroke-linecap="round"
						stroke-linejoin="round"
						stroke-width="2"
						d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"
					/>
				</svg>
				<h3 class="mt-2 text-sm font-medium text-ink">No Duplicates Found</h3>
				<p class="mt-1 text-sm text-muted">
					All {activeTab} records are unique. No duplicates detected.
				</p>
			</div>
		{:else}
			<!-- Duplicate Groups Display -->
			<div class="space-y-6">
				<!-- Group Navigation -->
				<div class="flex items-center justify-between bg-raised px-4 py-3 rounded-lg shadow">
					<div class="text-sm text-ink-soft">
						Group <span class="font-medium">{currentGroupIndex + 1}</span> of
						<span class="font-medium">{totalGroups}</span>
						<span class="ml-2 text-muted">({currentGroup.length} records in this group)</span>
					</div>

					<div class="flex items-center space-x-2">
						<button
							on:click={() => navigateGroup('prev')}
							disabled={currentGroupIndex === 0}
							class="px-3 py-1 border border-line-strong text-sm rounded-md text-ink-soft hover:bg-sunken disabled:opacity-50 disabled:cursor-not-allowed"
						>
							Previous
						</button>
						<button
							on:click={() => navigateGroup('next')}
							disabled={currentGroupIndex >= totalGroups - 1}
							class="px-3 py-1 border border-line-strong text-sm rounded-md text-ink-soft hover:bg-sunken disabled:opacity-50 disabled:cursor-not-allowed"
						>
							Next
						</button>
					</div>
				</div>

				<!-- Actions Bar -->
				{#if selectedRecords.size > 0}
					<div
						class="bg-brand-soft border border-brand-soft rounded-lg px-4 py-3 flex items-center justify-between"
					>
						<div class="text-sm text-brand-strong">
							{selectedRecords.size} record{selectedRecords.size > 1 ? 's' : ''} selected
						</div>
						<button
							on:click={handleDelete}
							disabled={$deleteMutation?.isPending}
							class="px-4 py-2 bg-danger text-on-solid text-sm rounded-md hover:bg-danger-strong disabled:opacity-50"
						>
							{$deleteMutation?.isPending ? 'Deleting...' : 'Delete Selected'}
						</button>
					</div>
				{/if}

				<!-- Records Table -->
				<div class="bg-raised shadow overflow-hidden sm:rounded-lg">
					<table class="min-w-full divide-y divide-line">
						<thead class="bg-surface">
							<tr>
								<th
									scope="col"
									class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider w-12"
								>
									Select
								</th>
								<th
									scope="col"
									class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
								>
									ID
								</th>
								{#if activeTab === 'cases'}
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Regulator ID
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Offender
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Result
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Fine Amount
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Sentence Date
									</th>
								{:else if activeTab === 'notices'}
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Regulator ID
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Ref Number
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Offender
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Type
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Issued Date
									</th>
								{:else}
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Name
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Company Number
									</th>
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
									>
										Inserted At
									</th>
								{/if}
							</tr>
						</thead>
						<tbody class="bg-raised divide-y divide-line">
							{#each currentGroup as record}
								<tr class="hover:bg-sunken {selectedRecords.has(record.id) ? 'bg-brand-soft' : ''}">
									<td class="px-6 py-4">
										<input
											type="checkbox"
											checked={selectedRecords.has(record.id)}
											on:change={() => toggleRecord(record.id)}
											class="h-4 w-4 text-brand focus:ring-focus border-line-strong rounded"
										/>
									</td>
									<td class="px-6 py-4 whitespace-nowrap text-sm font-mono text-muted">
										{record.id.slice(0, 8)}...
									</td>
									{#if activeTab === 'cases'}
										{@const c = record as CaseDuplicate}
										<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
											{c.regulator_id || '—'}
										</td>
										<td class="px-6 py-4 text-sm text-ink">{c.offender_name || '—'}</td>
										<td class="px-6 py-4 text-sm text-ink">{c.case_result || '—'}</td>
										<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
											{c.fine_amount ? `£${c.fine_amount.toLocaleString()}` : '—'}
										</td>
										<td class="px-6 py-4 whitespace-nowrap text-sm text-muted">
											{formatDate(c.sentence_date)}
										</td>
									{:else if activeTab === 'notices'}
										{@const n = record as NoticeDuplicate}
										<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
											{n.regulator_id || '—'}
										</td>
										<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
											{n.regulator_ref_number || '—'}
										</td>
										<td class="px-6 py-4 text-sm text-ink">{n.offender_name || '—'}</td>
										<td class="px-6 py-4 text-sm text-ink">{n.notice_type || '—'}</td>
										<td class="px-6 py-4 whitespace-nowrap text-sm text-muted">
											{formatDate(n.issued_date)}
										</td>
									{:else}
										{@const o = record as OffenderDuplicate}
										<td class="px-6 py-4 text-sm text-ink">{o.name || '—'}</td>
										<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
											{o.company_number || '—'}
										</td>
										<td class="px-6 py-4 whitespace-nowrap text-sm text-muted">
											{formatDate(o.inserted_at)}
										</td>
									{/if}
								</tr>
							{/each}
						</tbody>
					</table>
				</div>
			</div>
		{/if}
	</div>
</div>
