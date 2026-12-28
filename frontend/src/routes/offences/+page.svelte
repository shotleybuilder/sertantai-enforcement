<script lang="ts">
	/**
	 * Offences on GridLite: the server filters, sorts, groups and pages
	 * (`GET /api/grid/offences`; session 2026-12-28, gridlite for the other
	 * tables). Parent, reference, severity and the legislation's title are the
	 * server's computed columns.
	 */
	import RegulatorGrid from '$lib/grid/RegulatorGrid.svelte';
	import { formatDate, formatMoney, truncate } from '$lib/grid/format';
	import type { ColumnConfig } from '@shotleybuilder/svelte-gridlite-kit';

	const columns: ColumnConfig[] = [
		{ name: 'offence_description', label: 'Description', format: truncate(100), width: 340 },
		{ name: 'legislation_title', label: 'Legislation', width: 240 },
		{ name: 'legislation_part', label: 'Legislation part', width: 160 },
		{ name: 'parent_type', label: 'Parent type', width: 110 },
		{ name: 'parent_reference', label: 'Reference', width: 140 },
		{ name: 'fine', label: 'Fine', format: formatMoney, width: 120 },
		{ name: 'severity_category', label: 'Severity', width: 110 },
		{ name: 'sequence_number', label: 'Seq #', width: 80 },
		{ name: 'offence_reference', label: 'Offence reference', visible: false },
		{ name: 'created_at', label: 'Created', format: formatDate, visible: false },
		{ name: 'id', label: 'ID', visible: false },
		{ name: 'legislation_id', label: 'Legislation ID', visible: false },
		{ name: 'case_id', label: 'Case ID', visible: false },
		{ name: 'notice_id', label: 'Notice ID', visible: false }
	];

	const badges = {
		severity_category: {
			Low: 'text-ok-strong bg-ok-soft',
			Medium: 'text-warn-strong bg-warn-soft',
			High: 'text-danger-strong bg-danger-soft'
		}
	};
</script>

<svelte:head>
	<title>Offences | EHS Enforcement</title>
	<meta name="description" content="Browse offences and legislative breaches" />
</svelte:head>

<RegulatorGrid
	grid="offences"
	title="Offences"
	subtitle="Legislative breaches and violations"
	{columns}
	{badges}
	defaultSorting={[{ column: 'fine', direction: 'desc' }]}
/>
