<script lang="ts">
	/**
	 * Cases on GridLite: the server filters, sorts, groups and pages
	 * (`GET /api/grid/cases`; session 2026-12-28, gridlite for cases and
	 * notices). `?agency=<code>` starts it filtered to that agency. The totals
	 * strip follows the grid's filters and search (session 2026-12-28, grid
	 * totals).
	 */
	import RegulatorGrid from '$lib/grid/RegulatorGrid.svelte';
	import { formatDate, formatMoney, truncate } from '$lib/grid/format';
	import type { ColumnConfig } from '@shotleybuilder/svelte-gridlite-kit';

	const columns: ColumnConfig[] = [
		{ name: 'regulator_id', label: 'Reference', width: 140 },
		{ name: 'offence_action_date', label: 'Date', format: formatDate, width: 120 },
		{ name: 'agency_id', label: 'Agency', width: 100 },
		{ name: 'offence_result', label: 'Result', width: 160 },
		{ name: 'offence_action_type', label: 'Action type', width: 140 },
		{ name: 'offence_fine', label: 'Fine', format: formatMoney, width: 120 },
		{ name: 'offence_costs', label: 'Costs', format: formatMoney, width: 120 },
		{ name: 'offence_breaches', label: 'Breaches', format: truncate(100), width: 320 },
		{ name: 'offence_hearing_date', label: 'Hearing', format: formatDate, visible: false },
		{ name: 'case_reference', label: 'Case reference', visible: false },
		{ name: 'url', label: 'Source', width: 90 },
		{ name: 'id', label: 'ID', visible: false },
		{ name: 'offender_id', label: 'Offender ID', visible: false },
		// The laws its offences cite, for ?legislation= (the legislation page's links).
		{ name: 'legislation_ids', label: 'Legislation IDs', visible: false }
	];

	const totals = [
		{ label: 'Cases' },
		{ label: 'Fines', column: 'offence_fine', format: formatMoney },
		{ label: 'Costs', column: 'offence_costs', format: formatMoney }
	];
</script>

<svelte:head>
	<title>Enforcement Cases | EHS Enforcement</title>
	<meta name="description" content="Browse enforcement cases and prosecutions" />
</svelte:head>

<RegulatorGrid
	grid="cases"
	title="Enforcement Cases"
	subtitle="Browse enforcement cases, prosecutions, and convictions"
	{columns}
	{totals}
	defaultSorting={[{ column: 'offence_action_date', direction: 'desc' }]}
/>
