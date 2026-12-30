<script lang="ts">
	/**
	 * Notices on GridLite: the server filters, sorts, groups and pages
	 * (`GET /api/grid/notices`; session 2026-12-28, gridlite for cases and
	 * notices), so every notice can be browsed, a page at a time, with no
	 * 5,000-row cap. `date` is the notice's one date (the server's computed
	 * column: FRA and SEPA set `notice_date`, HSE `offence_action_date`).
	 * `?agency=<code>` starts it filtered to that agency.
	 */
	import RegulatorGrid from '$lib/grid/RegulatorGrid.svelte';
	import { formatDate, truncate } from '$lib/grid/format';
	import type { ColumnConfig } from '@shotleybuilder/svelte-gridlite-kit';

	const columns: ColumnConfig[] = [
		{ name: 'regulator_id', label: 'Reference', width: 140 },
		{ name: 'date', label: 'Date', format: formatDate, width: 120 },
		{ name: 'agency_id', label: 'Agency', width: 100 },
		{ name: 'offence_action_type', label: 'Notice type', width: 180 },
		{ name: 'operative_date', label: 'Operative', format: formatDate, width: 120 },
		{ name: 'compliance_date', label: 'Compliance', format: formatDate, width: 120 },
		{ name: 'offence_breaches', label: 'Breaches', format: truncate(80), width: 300 },
		{
			name: 'environmental_impact',
			label: 'Environmental impact',
			format: truncate(50),
			width: 200
		},
		{ name: 'url', label: 'Source', width: 90 },
		{ name: 'notice_date', label: 'Notice date', format: formatDate, visible: false },
		{ name: 'offence_action_date', label: 'Action date', format: formatDate, visible: false },
		{ name: 'notice_status', label: 'Status', visible: false },
		{ name: 'id', label: 'ID', visible: false },
		{ name: 'offender_id', label: 'Offender ID', visible: false },
		// The laws its offences cite, for ?legislation= (the legislation page's links).
		{ name: 'legislation_ids', label: 'Legislation IDs', visible: false }
	];
</script>

<svelte:head>
	<title>Enforcement Notices | EHS Enforcement</title>
	<meta name="description" content="Browse enforcement notices" />
</svelte:head>

<RegulatorGrid
	grid="notices"
	title="Enforcement Notices"
	subtitle="Browse improvement, prohibition and enforcement notices"
	{columns}
	defaultSorting={[{ column: 'date', direction: 'desc' }]}
/>
