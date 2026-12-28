<script lang="ts">
	/**
	 * Legislation on GridLite: the server filters, sorts, groups and pages
	 * (`GET /api/grid/legislation`; session 2026-12-28, gridlite for the other
	 * tables). Each title links to its page, `/legislation/<id>`.
	 */
	import RegulatorGrid from '$lib/grid/RegulatorGrid.svelte';
	import { formatDate } from '$lib/grid/format';
	import type { ColumnConfig } from '@shotleybuilder/svelte-gridlite-kit';

	const columns: ColumnConfig[] = [
		{ name: 'legislation_title', label: 'Title', width: 340 },
		{ name: 'legislation_year', label: 'Year', width: 80 },
		{ name: 'legislation_number', label: 'Number', width: 90 },
		{ name: 'legislation_type', label: 'Type', width: 120 },
		{ name: 'total_offences', label: 'Offences', width: 100 },
		{ name: 'total_cases', label: 'Cases', width: 90 },
		{ name: 'total_notices', label: 'Notices', width: 90 },
		{ name: 'first_used_date', label: 'First used', format: formatDate, width: 120 },
		{ name: 'last_used_date', label: 'Last used', format: formatDate, width: 120 },
		{ name: 'legislation_url', label: 'legislation.gov.uk', visible: false },
		{ name: 'id', label: 'ID', visible: false }
	];

	const link = {
		column: 'legislation_title',
		href: (row: Record<string, unknown>) => `/legislation/${String(row.id)}`
	};
</script>

<svelte:head>
	<title>Legislation | EHS Enforcement</title>
	<meta name="description" content="UK environmental, health, and safety legislation reference" />
</svelte:head>

<RegulatorGrid
	grid="legislation"
	title="Legislation"
	subtitle="UK Acts, Regulations, and Orders referenced in enforcement actions"
	{columns}
	{link}
	defaultSorting={[{ column: 'total_offences', direction: 'desc' }]}
/>
