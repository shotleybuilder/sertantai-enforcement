<script lang="ts">
	import PageShell from '$lib/sertantai/PageShell.svelte';
	import PageHeader from '$lib/sertantai/PageHeader.svelte';
	import { onMount } from 'svelte';
	import { page } from '$app/state';
	import { agencyIdFromUrl } from '$lib/data/agencies';
	import {
		notices as cachedNotices,
		noticesState,
		searchNotices,
		NOTICES_CAP,
		type NoticesSearchParams
	} from '$lib/data/notices';
	import {
		createSvelteTable,
		getCoreRowModel,
		getSortedRowModel,
		getFilteredRowModel,
		getPaginationRowModel
	} from '@tanstack/svelte-table';
	import type { ColumnDef, SortingState, PaginationState } from '@tanstack/svelte-table';
	import type { Notice } from '$lib/db/schema';
	import { escapeHtml } from '$lib/utils/html';

	// State
	let loading = true;

	// Table state
	let sorting: SortingState = [{ id: 'notice_date', desc: true }];
	let pagination: PaginationState = {
		pageIndex: 0,
		pageSize: 20
	};

	// Search/filter state
	let searchTerm = '';
	let searchDebounceTimer: ReturnType<typeof setTimeout> | null = null;
	let agencyFilter = '';
	let agencyCode = ''; // the ?agency= code, for the chip
	let noticeTypeFilter = '';
	let dateFrom = '';
	let dateTo = '';

	// The first view is the server's default window (the last 12 months)
	// ?agency=<code> (the dashboard's and /agencies' links) starts it filtered.
	onMount(async () => {
		agencyCode = page.url.searchParams.get('agency') ?? '';
		agencyFilter = (await agencyIdFromUrl(page.url)) ?? '';
		if (agencyFilter) await triggerSearch();
		else await searchNotices();
		loading = false;
	});

	// Column definitions
	const columns: ColumnDef<Notice>[] = [
		{
			accessorKey: 'regulator_id',
			header: 'Regulator ID',
			cell: (info) => escapeHtml(info.getValue() || 'N/A'),
			enableSorting: true
		},
		{
			accessorKey: 'notice_date',
			header: 'Notice Date',
			cell: (info) => escapeHtml(formatDate(info.getValue() as string)),
			enableSorting: true,
			sortingFn: 'datetime'
		},
		{
			accessorKey: 'operative_date',
			header: 'Operative Date',
			cell: (info) => escapeHtml(formatDate(info.getValue() as string)),
			enableSorting: true,
			sortingFn: 'datetime'
		},
		{
			accessorKey: 'compliance_date',
			header: 'Compliance Date',
			cell: (info) => escapeHtml(formatDate(info.getValue() as string)),
			enableSorting: true,
			sortingFn: 'datetime'
		},
		{
			accessorKey: 'offence_action_type',
			header: 'Notice Type',
			cell: (info) => {
				const type = info.getValue() as string;
				if (!type) return 'N/A';
				// Display as badge
				return `<span class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-medium bg-brand-soft text-brand-strong">${escapeHtml(type)}</span>`;
			},
			enableSorting: true
		},
		{
			accessorKey: 'offence_breaches',
			header: 'Breaches',
			cell: (info) => {
				const breaches = info.getValue() as string;
				if (!breaches) return 'N/A';
				return escapeHtml(breaches.length > 80 ? breaches.substring(0, 80) + '...' : breaches);
			}
		},
		{
			accessorKey: 'environmental_impact',
			header: 'Environmental Impact',
			cell: (info) => {
				const impact = info.getValue() as string;
				if (!impact) return '—';
				return escapeHtml(impact.length > 50 ? impact.substring(0, 50) + '...' : impact);
			}
		},
		{
			id: 'agency',
			header: 'Agency',
			accessorFn: (row) => row.agency_id,
			cell: (info) => {
				const id = info.getValue() as string;
				return id ? escapeHtml(id.substring(0, 8)) + '...' : 'N/A';
			}
		},
		{
			id: 'actions',
			header: 'Actions',
			cell: (info) => {
				const noticeId = info.row.original.id;
				return `<a href="/notices/${encodeURIComponent(noticeId)}" class="text-brand hover:text-brand-strong font-medium">View</a>`;
			}
		}
	];

	// Reactive table data from Svelte store
	$: data = $cachedNotices || [];

	// Local refining only: the dates, agency and type define the set, so the
	// server answers them (searchNotices); the search text also narrows the
	// loaded rows at once, before its debounced search reaches the server.
	$: filteredData = data.filter((notice) => {
		if (!searchTerm) return true;
		const term = searchTerm.toLowerCase();
		const searchable = [
			notice.regulator_id,
			notice.notice_body,
			notice.offence_breaches,
			notice.regulator_ref_number
		]
			.filter(Boolean)
			.join(' ')
			.toLowerCase();
		return searchable.includes(term);
	});

	// TanStack Table instance
	$: table = createSvelteTable({
		data: filteredData,
		columns,
		state: {
			sorting,
			pagination
		},
		onSortingChange: (updater) => {
			sorting = typeof updater === 'function' ? updater(sorting) : updater;
		},
		onPaginationChange: (updater) => {
			pagination = typeof updater === 'function' ? updater(pagination) : updater;
		},
		getCoreRowModel: getCoreRowModel(),
		getSortedRowModel: getSortedRowModel(),
		getFilteredRowModel: getFilteredRowModel(),
		getPaginationRowModel: getPaginationRowModel()
	});

	// Handle search with debounce
	function handleSearchInput(event: Event) {
		const input = event.target as HTMLInputElement;
		searchTerm = input.value;

		// Clear existing timer
		if (searchDebounceTimer) {
			clearTimeout(searchDebounceTimer);
		}

		// Debounce search (500ms)
		searchDebounceTimer = setTimeout(triggerSearch, 500);
	}

	// Search the server with the current filters; none is the default window.
	// A search over the cap leaves the rows on screen (noticesState.cappedCount).
	async function triggerSearch() {
		const params: NoticesSearchParams = {
			searchTerm: searchTerm.trim() || undefined,
			agencyId: agencyFilter || undefined,
			noticeType: noticeTypeFilter || undefined,
			dateFrom: dateFrom || undefined,
			dateTo: dateTo || undefined
		};
		await searchNotices(params);
	}

	// The agency chip's Show all: drop the agency, keep the other filters
	async function showAllAgencies() {
		agencyFilter = '';
		await triggerSearch();
	}

	// Clear all filters and go back to the default window
	async function clearFilters() {
		searchTerm = '';
		agencyFilter = '';
		noticeTypeFilter = '';
		dateFrom = '';
		dateTo = '';
		if (searchDebounceTimer) {
			clearTimeout(searchDebounceTimer);
		}
		await searchNotices();
	}

	// Format date
	function formatDate(dateString: string | null): string {
		if (!dateString) return 'N/A';
		try {
			const date = new Date(dateString);
			return date.toLocaleDateString('en-GB', {
				year: 'numeric',
				month: 'short',
				day: 'numeric'
			});
		} catch {
			return 'Invalid date';
		}
	}
</script>

<svelte:head>
	<title>Enforcement Notices | EHS Enforcement</title>
	<meta name="description" content="Browse enforcement notices and improvement notices" />
</svelte:head>

<PageShell width="full">
	<PageHeader
		title="Enforcement Notices"
		subtitle="Browse enforcement notices and improvement notices"
	>
		{#snippet actions()}
			{#if agencyFilter}
				<span
					class="inline-flex items-center gap-2 rounded-full bg-brand-soft px-3 py-1 text-sm text-ink"
					data-testid="agency-chip"
				>
					Agency: {agencyCode.toUpperCase()}
					<button
						type="button"
						class="text-brand hover:text-brand-strong"
						onclick={showAllAgencies}
					>
						Show all
					</button>
				</span>
			{/if}
		{/snippet}
	</PageHeader>

	<!-- Over the cap: the search wasn't loaded -->
	{#if $noticesState.cappedCount !== null}
		<div
			class="mb-6 p-4 rounded-lg bg-warn-soft border border-warn-soft"
			data-testid="notices-capped"
		>
			<p class="font-medium text-warn-strong">
				{$noticesState.cappedCount.toLocaleString()} notices match. Narrow the filters to see them (the
				limit is {NOTICES_CAP.toLocaleString()}).
			</p>
			<p class="mt-1 text-sm text-warn-strong">The notices below are from your previous search.</p>
		</div>
	{/if}

	<!-- SSR or Loading State -->
	{#if loading}
		<div class="flex items-center justify-center py-12">
			<div class="text-center">
				<div
					class="inline-block animate-spin rounded-full h-12 w-12 border-b-2 border-brand mb-4"
				></div>
				<p class="text-ink-soft">Loading notices...</p>
			</div>
		</div>

		<!-- Error State -->
	{:else if $noticesState.error}
		<div class="bg-danger-soft border border-danger-soft rounded-lg p-6">
			<h3 class="text-danger-strong font-semibold mb-2">Load error</h3>
			<p class="text-danger-strong">{$noticesState.error}</p>
		</div>

		<!-- Notices Table -->
	{:else}
		<!-- Stats Card -->
		<div class="bg-raised border border-line rounded-lg p-4 mb-6">
			<div class="text-sm text-ink-soft mb-1">Notices</div>
			<div class="text-2xl font-bold text-ink">{filteredData.length.toLocaleString()}</div>
			<div class="text-xs text-muted mt-1" data-testid="notices-scope">
				{#if $noticesState.defaultWindow}
					Showing {$noticesState.count.toLocaleString()} notices from the last 12 months. Search or set
					dates to see others.
				{:else}
					{$noticesState.count.toLocaleString()} notices match your search
				{/if}
			</div>
		</div>

		<!-- Search & Filters Panel -->
		<div class="bg-raised border border-line rounded-lg p-6 mb-6">
			<div class="flex items-center justify-between mb-4">
				<h2 class="text-lg font-semibold text-ink">Search & Filters</h2>
				<button
					onclick={clearFilters}
					class="text-sm text-brand hover:text-brand-strong font-medium"
				>
					Clear All
				</button>
			</div>

			<div class="grid grid-cols-1 md:grid-cols-2 gap-4">
				<!-- Search Input -->
				<div class="md:col-span-2">
					<label for="search" class="block text-sm font-medium text-ink-soft mb-1">
						🔍 Search (regulator ID, body, breaches)
					</label>
					<input
						id="search"
						type="text"
						value={searchTerm}
						oninput={handleSearchInput}
						placeholder="Search notices..."
						class="w-full px-3 py-2 border border-line-strong rounded-md focus:outline-none focus:ring-2 focus:ring-focus"
					/>
					<p class="mt-1 text-xs text-muted">
						Narrows the notices below as you type, then searches all notices
					</p>
				</div>

				<!-- Date From -->
				<div>
					<label for="dateFrom" class="block text-sm font-medium text-ink-soft mb-1">
						Notice Date From
					</label>
					<input
						id="dateFrom"
						type="date"
						bind:value={dateFrom}
						onchange={triggerSearch}
						class="w-full px-3 py-2 border border-line-strong rounded-md focus:outline-none focus:ring-2 focus:ring-focus"
					/>
				</div>

				<!-- Date To -->
				<div>
					<label for="dateTo" class="block text-sm font-medium text-ink-soft mb-1">
						Notice Date To
					</label>
					<input
						id="dateTo"
						type="date"
						bind:value={dateTo}
						onchange={triggerSearch}
						class="w-full px-3 py-2 border border-line-strong rounded-md focus:outline-none focus:ring-2 focus:ring-focus"
					/>
				</div>

				<!-- Search Button -->
				<div class="md:col-span-2">
					<button
						onclick={triggerSearch}
						disabled={$noticesState.phase === 'loading'}
						class="w-full px-4 py-2 bg-brand text-on-solid font-medium rounded-md hover:bg-brand-strong disabled:opacity-50 disabled:cursor-not-allowed"
					>
						{#if $noticesState.phase === 'loading'}
							Searching...
						{:else}
							Search Notices
						{/if}
					</button>
				</div>
			</div>

			<div class="mt-4 text-sm text-ink-soft">
				Showing {filteredData.length} of {$cachedNotices.length} notices
			</div>
		</div>

		<!-- Table -->
		<div class="bg-raised border border-line rounded-lg overflow-hidden">
			<div class="overflow-x-auto">
				<table class="min-w-full divide-y divide-line">
					<thead class="bg-surface">
						{#each $table.getHeaderGroups() as headerGroup}
							<tr>
								{#each headerGroup.headers as header}
									<th
										scope="col"
										class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider cursor-pointer hover:bg-sunken select-none"
										onclick={(event) => {
											if (header.column.getCanSort()) {
												header.column.getToggleSortingHandler()?.(event);
											}
										}}
									>
										<div class="flex items-center gap-2">
											{#if !header.isPlaceholder}
												{#if typeof header.column.columnDef.header === 'function'}
													{header.column.columnDef.header(header.getContext())}
												{:else}
													{header.column.columnDef.header}
												{/if}
											{/if}
											{#if header.column.getIsSorted()}
												<span class="text-brand">
													{header.column.getIsSorted() === 'asc' ? '↑' : '↓'}
												</span>
											{/if}
										</div>
									</th>
								{/each}
							</tr>
						{/each}
					</thead>
					<tbody class="bg-raised divide-y divide-line">
						{#each $table.getRowModel().rows as row}
							<tr class="hover:bg-sunken">
								{#each row.getVisibleCells() as cell}
									<td class="px-6 py-4 text-sm text-ink">
										{#if typeof cell.column.columnDef.cell === 'function'}
											<!-- eslint-disable-next-line svelte/no-at-html-tags -- every cell function escapes its data -->
											{@html cell.column.columnDef.cell(cell.getContext())}
										{:else}
											{cell.getValue()}
										{/if}
									</td>
								{/each}
							</tr>
						{/each}
					</tbody>
				</table>
			</div>

			<!-- Pagination -->
			<div class="bg-surface px-6 py-4 flex items-center justify-between border-t border-line">
				<div class="flex items-center gap-2">
					<span class="text-sm text-ink-soft">Rows per page:</span>
					<select
						bind:value={pagination.pageSize}
						onchange={() => {
							pagination = { ...pagination, pageIndex: 0 };
						}}
						class="border border-line-strong rounded-md px-2 py-1 text-sm focus:outline-none focus:ring-2 focus:ring-focus"
					>
						<option value={20}>20</option>
						<option value={50}>50</option>
						<option value={100}>100</option>
					</select>
				</div>

				<div class="flex items-center gap-2">
					<span class="text-sm text-ink-soft">
						Page {$table.getState().pagination.pageIndex + 1} of {$table.getPageCount()}
					</span>
					<button
						onclick={() => $table.previousPage()}
						disabled={!$table.getCanPreviousPage()}
						class="px-3 py-1 border border-line-strong rounded-md text-sm font-medium text-ink-soft hover:bg-sunken disabled:opacity-50 disabled:cursor-not-allowed"
					>
						Previous
					</button>
					<button
						onclick={() => $table.nextPage()}
						disabled={!$table.getCanNextPage()}
						class="px-3 py-1 border border-line-strong rounded-md text-sm font-medium text-ink-soft hover:bg-sunken disabled:opacity-50 disabled:cursor-not-allowed"
					>
						Next
					</button>
				</div>
			</div>
		</div>
	{/if}
</PageShell>
