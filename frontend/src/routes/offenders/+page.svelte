<script lang="ts">
	/**
	 * Offenders on GridLite: the server filters, sorts, groups and pages
	 * (`GET /api/grid/offenders`; session 2026-12-28, gridlite for the other
	 * tables). The totals count live cases and notices.
	 */
	import RegulatorGrid from '$lib/grid/RegulatorGrid.svelte';
	import { formatDate, formatMoney } from '$lib/grid/format';
	import type { ColumnConfig } from '@shotleybuilder/svelte-gridlite-kit';

	const columns: ColumnConfig[] = [
		{ name: 'name', label: 'Name', width: 260 },
		{ name: 'company_registration_number', label: 'Company no.', width: 130 },
		{ name: 'business_type', label: 'Business type', width: 140 },
		{ name: 'local_authority', label: 'Local authority', width: 160 },
		{ name: 'industry', label: 'Industry', width: 180 },
		{ name: 'total_cases', label: 'Cases', width: 90 },
		{ name: 'total_notices', label: 'Notices', width: 90 },
		{ name: 'total_fines', label: 'Total fines', format: formatMoney, width: 130 },
		{ name: 'town', label: 'Town', visible: false },
		{ name: 'county', label: 'County', visible: false },
		{ name: 'postcode', label: 'Postcode', visible: false },
		{ name: 'first_seen_date', label: 'First seen', format: formatDate, visible: false },
		{ name: 'last_seen_date', label: 'Last seen', format: formatDate, visible: false },
		{ name: 'id', label: 'ID', visible: false }
	];
</script>

<svelte:head>
	<title>Offenders | EHS Enforcement</title>
	<meta name="description" content="Search enforcement offenders and companies" />
</svelte:head>

<RegulatorGrid
	grid="offenders"
	title="Offenders"
	subtitle="Companies and individuals subject to enforcement action"
	{columns}
	defaultSorting={[{ column: 'total_fines', direction: 'desc' }]}
/>
