<script lang="ts">
	/**
	 * A list page's grid: GridLite over the HTTP adapter (`gridAdapter`), with
	 * saved views in localStorage (`viewStorage`), each row's source (`url`) as
	 * a link to the regulator's page, and a row detail panel. With an
	 * `agency_id` column it also has the `?agency=` starting filter and its
	 * chip, and agency ids labelled by code. With a `legislation_ids` column it
	 * has the `?legislation=` starting filter and its chip (session 2026-12-30,
	 * legislation links). `link` makes one column a link to
	 * an app page, and `badges` colours a column's values. `totals` adds a
	 * strip of the count and sums over the rows the grid's filters and search
	 * select, from enforcement's `totals` kind (session 2026-12-28, grid
	 * totals). Cases, notices,
	 * offenders, offences and legislation use it (sessions 2026-12-28, gridlite
	 * for cases and notices, and for the other tables). After
	 * sertantai-compliance's glossary page.
	 */
	import { onDestroy, onMount } from 'svelte';
	import { get } from 'svelte/store';
	import { browser } from '$app/env';
	import { page } from '$app/state';
	import PageShell from '$lib/sertantai/PageShell.svelte';
	import PageHeader from '$lib/sertantai/PageHeader.svelte';
	import { GridLite } from '@shotleybuilder/svelte-gridlite-kit';
	import '@shotleybuilder/svelte-gridlite-kit/styles';
	import type {
		ColumnConfig,
		FilterCondition,
		GridState,
		SortConfig
	} from '@shotleybuilder/svelte-gridlite-kit';
	import { initViewStore, SaveViewModal, ViewSidebar } from '@shotleybuilder/svelte-gridlite-views';
	import type {
		SavedView,
		ViewConfig,
		ViewStoreBundle
	} from '@shotleybuilder/svelte-gridlite-views';
	import { encodeDescriptor } from '@shotleybuilder/gridlite-adapter-http';
	import { apiUrl, authFetch } from '$lib/auth/client';
	import { gridAdapter, type GridAdapter, type GridName } from './adapter';
	import { agencyFilters, legislationFilters, sidebarKey, viewStorage } from './storage';
	import { loadAgencies } from '$lib/data/agencies';
	import { loadTable } from '$lib/data/tables';
	import { loadSession, session } from '$lib/stores/auth';
	import type { Agency, Legislation } from '$lib/db/schema';

	type TotalEntry = { label: string; column?: string; format?: (v: unknown) => string };

	interface Props {
		grid: GridName;
		title: string;
		subtitle: string;
		/** The grid's columns; `agency_id` gets the agency codes added. */
		columns: ColumnConfig[];
		defaultSorting: SortConfig[];
		/** One column shown as a link to an app page, e.g. the legislation's own. */
		link?: { column: string; href: (row: Record<string, unknown>) => string };
		/** A column's values as coloured badges: column → value → token classes. */
		badges?: Record<string, Record<string, string>>;
		/**
		 * A strip over the rows the filters and search select: an entry with a
		 * `column` is that column's sum (the spec's `totals`), one without is
		 * the count.
		 */
		totals?: TotalEntry[];
	}

	let {
		grid,
		title,
		subtitle,
		columns,
		defaultSorting,
		link,
		badges = {},
		totals = []
	}: Props = $props();

	// Fixed per page: only grids with an agency column load the agencies or
	// read ?agency=.
	// svelte-ignore state_referenced_locally
	const hasAgency = columns.some((c) => c.name === 'agency_id');
	// Fixed per page too: grids with a legislation_ids column (cases, notices)
	// read ?legislation=.
	// svelte-ignore state_referenced_locally
	const hasLegislation = columns.some((c) => c.name === 'legislation_ids');

	let ready = $state(false);
	let error = $state<string | null>(null);
	let adapter = $state<GridAdapter | null>(null);
	let viewStore = $state<ViewStoreBundle | null>(null);
	let gridRef = $state<GridLite | undefined>();
	let agencies = $state<Agency[]>([]);
	let agencyCode = $state('');
	let agencyId = $state<string | null>(null);
	// Fixed at mount: a changed config would reset the grid.
	let legislationId = $state<string | null>(null);
	let legislationTitle = $state<string | null>(null);
	let startFilters = $state.raw<
		(ReturnType<typeof agencyFilters>[number] | ReturnType<typeof legislationFilters>[number])[]
	>([]);
	let sidebarVisible = $state(false);
	let showSaveModal = $state(false);
	let capturedConfig = $state.raw<ViewConfig | null>(null);
	let latestState: GridState | null = null;

	type Totals = { count: number; sums: Record<string, unknown> };
	let totalsBody = $state.raw<Totals | null>(null);
	let totalsPending = $state(false);
	let totalsFailed = $state(false);
	let totalsKey = '';
	let totalsSeq = 0;
	let totalsTimer: ReturnType<typeof setTimeout> | undefined;
	const TOTALS_DEBOUNCE_MS = 250;

	// The same filters, logic and search the grid sends, so the same rows.
	function totalsDescriptor(state: GridState) {
		return $state.snapshot({
			filters: state.filters,
			filterLogic: state.filterLogic,
			globalSearch: state.globalSearch || undefined
		});
	}

	function stateChanged(state: GridState) {
		latestState = state;
		if (totals.length === 0) return;
		const d = encodeDescriptor(totalsDescriptor(state));
		if (d === totalsKey) return;
		totalsKey = d;
		totalsPending = true;
		clearTimeout(totalsTimer);
		totalsTimer = setTimeout(() => loadTotals(d), TOTALS_DEBOUNCE_MS);
	}

	// Answers can land out of order: only the newest request's is kept.
	async function loadTotals(d: string) {
		const seq = ++totalsSeq;
		try {
			const res = await authFetch(
				apiUrl(`/api/grid/${grid}/totals?d=${d}`),
				{},
				{ onAuthFail: 'return' }
			);
			if (!res.ok) throw new Error(`totals: ${res.status}`);
			const body = (await res.json()) as Totals;
			if (seq !== totalsSeq) return;
			totalsBody = body;
			totalsFailed = false;
		} catch {
			if (seq === totalsSeq) totalsFailed = true;
		} finally {
			if (seq === totalsSeq) totalsPending = false;
		}
	}

	function totalText(entry: TotalEntry) {
		if (!totalsBody) return '…';
		const value = entry.column ? totalsBody.sums[entry.column] : totalsBody.count;
		if (entry.format) return entry.format(value);
		return typeof value === 'number' ? value.toLocaleString('en-GB') : '—';
	}

	const codeById = $derived(new Map(agencies.map((a) => [a.id, a.code.toUpperCase()])));

	const gridColumns = $derived<ColumnConfig[]>(
		columns.map((c) =>
			c.name === 'agency_id'
				? {
						...c,
						dataType: 'select',
						selectOptions: agencies.map((a) => ({ value: a.id, label: a.code.toUpperCase() })),
						format: (v: unknown) => (typeof v === 'string' ? (codeById.get(v) ?? v) : '—')
					}
				: c
		)
	);

	const byName = $derived(new Map(gridColumns.map((c) => [c.name, c])));

	function text(column: string, value: unknown): string {
		const format = byName.get(column)?.format;
		if (format) return format(value);
		return value === null || value === undefined || value === '' ? '—' : String(value);
	}

	/** A regulator's page, only over http(s). */
	const sourceUrl = (value: unknown) =>
		typeof value === 'string' && /^https?:\/\//i.test(value) ? value : null;

	onMount(async () => {
		if (!browser) return;
		try {
			// The agencies label agency_id and resolve ?agency=; a failure leaves
			// the grid unlabelled and unfiltered rather than failing the page.
			if (hasAgency) {
				agencies = await loadAgencies().catch(() => []);
				agencyCode = page.url.searchParams.get('agency')?.trim().toLowerCase() ?? '';
				agencyId = agencies.find((a) => a.code.toLowerCase() === agencyCode)?.id ?? null;
				startFilters = agencyFilters(agencyId);
			}

			// ?legislation=<id> filters at once; its title, for the chip, loads
			// beside the grid, and a failure leaves the chip's fallback.
			if (hasLegislation) {
				const filters = legislationFilters(page.url.searchParams.get('legislation'));
				if (filters.length > 0) {
					legislationId = String(filters[0].value);
					startFilters = [...startFilters, ...filters];
					loadTable<Legislation>('legislation')
						.then((rows) => {
							const law = rows.find((l) => l.id === legislationId);
							if (law && legislationId) legislationTitle = law.legislation_title;
						})
						.catch(() => {});
				}
			}

			const storage = viewStorage(get(session) ?? (await loadSession()));
			await storage.init?.();
			viewStore = initViewStore(storage, grid);
			const a = gridAdapter(grid, storage);
			await a.init();
			adapter = a;
			ready = true;
		} catch (err) {
			error = err instanceof Error ? err.message : String(err);
		}
	});

	onDestroy(() => {
		clearTimeout(totalsTimer);
		viewStore?.destroy();
	});

	function showAll() {
		agencyId = null;
		legislationId = null;
		gridRef?.setFilters([]);
	}

	// A plain copy: the grid's state is a Svelte proxy, and the view storage
	// copies configs with structuredClone, which can't clone a proxy.
	function capture(state: GridState): ViewConfig {
		return $state.snapshot({
			filters: state.filters as FilterCondition[],
			filterLogic: state.filterLogic,
			sorting: state.sorting,
			grouping: state.grouping,
			columnVisibility: state.columnVisibility,
			columnOrder: state.columnOrder,
			columnWidths: state.columnSizing,
			pageSize: state.pagination.pageSize
		}) as ViewConfig;
	}

	function saveView() {
		if (!latestState) return;
		capturedConfig = capture(latestState);
		showSaveModal = true;
	}

	function viewSelected(e: CustomEvent<{ view: SavedView }>) {
		const cfg = e.detail.view.config;
		agencyId = null;
		legislationId = null;
		gridRef?.applyConfig({
			filters: cfg.filters as FilterCondition[],
			filterLogic: cfg.filterLogic,
			sorting: cfg.sorting,
			grouping: cfg.grouping,
			columnVisibility: cfg.columnVisibility,
			columnOrder: cfg.columnOrder
		});
		sidebarVisible = false;
	}
</script>

<div class="relative flex flex-1">
	{#if sidebarVisible}
		<!-- svelte-ignore a11y_click_events_have_key_events -->
		<!-- svelte-ignore a11y_no_static_element_interactions -->
		<div
			class="fixed inset-0 z-30 bg-surface/75 backdrop-blur-sm lg:hidden"
			onclick={() => (sidebarVisible = false)}
		></div>
	{/if}

	{#if viewStore && ready}
		<div
			class="shrink-0 {sidebarVisible
				? 'fixed inset-y-0 left-0 z-40 lg:static lg:z-auto'
				: 'hidden lg:block'}"
		>
			<ViewSidebar
				{viewStore}
				storageKey={sidebarKey(grid)}
				isDocked={true}
				on:viewSelected={viewSelected}
			/>
		</div>
	{/if}

	<div class="min-w-0 flex-1">
		<PageShell width="full">
			<PageHeader {title} {subtitle}>
				{#snippet actions()}
					<div class="flex flex-wrap items-center gap-2">
						{#if agencyId}
							<span
								class="inline-flex items-center gap-2 rounded-full bg-brand-soft px-3 py-1 text-sm text-ink"
								data-testid="agency-chip"
							>
								Agency: {agencyCode.toUpperCase()}
								<button type="button" class="text-brand hover:text-brand-strong" onclick={showAll}>
									Show all
								</button>
							</span>
						{/if}
						{#if legislationId}
							<span
								class="inline-flex items-center gap-2 rounded-full bg-brand-soft px-3 py-1 text-sm text-ink"
								data-testid="legislation-chip"
							>
								Legislation: {legislationTitle ?? 'selected law'}
								<button type="button" class="text-brand hover:text-brand-strong" onclick={showAll}>
									Show all
								</button>
							</span>
						{/if}
						{#if ready}
							<button
								type="button"
								class="rounded-md border border-line-strong px-3 py-1.5 text-sm text-ink-soft hover:bg-sunken lg:hidden"
								onclick={() => (sidebarVisible = !sidebarVisible)}
							>
								Views
							</button>
						{/if}
					</div>
				{/snippet}
			</PageHeader>

			{#if totals.length > 0 && ready && !error && !totalsFailed}
				<dl
					class="mb-4 grid grid-cols-1 gap-2 sm:flex sm:flex-wrap sm:gap-x-8"
					data-testid="totals"
					aria-busy={totalsPending}
				>
					{#each totals as entry (entry.label)}
						<div class="flex items-baseline gap-2">
							<dt class="text-sm text-ink-soft">{entry.label}</dt>
							<dd
								class="text-lg font-semibold text-ink tabular-nums {totalsPending
									? 'opacity-60'
									: ''}"
							>
								{totalText(entry)}
							</dd>
						</div>
					{/each}
				</dl>
			{/if}

			{#if error}
				<div class="rounded-lg border border-danger-soft bg-danger-soft p-4" role="alert">
					<p class="text-sm text-danger-strong">Couldn't load the grid: {error}</p>
				</div>
			{:else if !ready || !adapter}
				<div class="py-12 text-center text-ink-soft" data-testid="grid-loading">Loading…</div>
			{:else}
				{#snippet toolbarStart()}
					<button
						type="button"
						onclick={saveView}
						class="rounded-md bg-brand px-4 py-2 text-sm font-medium text-on-solid hover:bg-brand-strong focus:outline-none focus:ring-2 focus:ring-focus"
					>
						Save as view
					</button>
				{/snippet}

				{#snippet cell({
					value,
					row,
					column
				}: {
					value: unknown;
					row: Record<string, unknown>;
					column: string;
				})}
					{#if column === 'url' && sourceUrl(value)}
						<a
							href={sourceUrl(value)}
							target="_blank"
							rel="noopener noreferrer"
							class="font-medium text-brand hover:text-brand-strong"
						>
							Source
						</a>
					{:else if link && column === link.column && value !== null && value !== undefined}
						<a href={link.href(row)} class="font-medium text-brand hover:text-brand-strong">
							{text(column, value)}
						</a>
					{:else if badges[column] && typeof value === 'string' && badges[column][value]}
						<span
							class="rounded-full px-2 py-1 text-xs font-medium {badges[column][value]}"
							data-testid="badge"
						>
							{value}
						</span>
					{:else}
						{text(column, value)}
					{/if}
				{/snippet}

				<GridLite
					bind:this={gridRef}
					{adapter}
					{toolbarStart}
					{cell}
					onStateChange={stateChanged}
					config={{
						id: grid,
						columns: gridColumns,
						defaultSorting,
						defaultFilters: startFilters,
						pagination: { pageSize: 25, pageSizeOptions: [25, 50, 100] }
					}}
					features={{
						columnVisibility: true,
						columnResizing: true,
						columnReordering: true,
						filtering: true,
						sorting: true,
						pagination: true,
						grouping: true,
						globalSearch: true,
						rowDetail: true
					}}
				/>
			{/if}
		</PageShell>
	</div>
</div>

{#if showSaveModal && viewStore && capturedConfig}
	<SaveViewModal
		bind:open={showSaveModal}
		{viewStore}
		config={capturedConfig}
		on:close={() => (showSaveModal = false)}
	/>
{/if}
