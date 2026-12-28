<script lang="ts">
	/**
	 * The dashboard's recent activity: the few rows the dashboard stats send
	 * (`recent_activity`), as a plain table with no grid library (session
	 * 2026-12-28, gridlite for the other tables). It scrolls sideways on a
	 * phone.
	 */
	import type { DashboardStats } from '$lib/query/dashboard';

	type Activity = DashboardStats['recent_activity'][number];

	let { data = [] }: { data?: Activity[] } = $props();

	function formatDate(value: string | null | undefined): string {
		if (!value) return '—';
		const date = new Date(value);
		if (Number.isNaN(date.getTime())) return '—';
		return date.toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric' });
	}

	/** A regulator's page, only over http(s). */
	const sourceUrl = (value: unknown) =>
		typeof value === 'string' && /^https?:\/\//i.test(value) ? value : null;
</script>

{#if data.length === 0}
	<div class="rounded-lg border border-line bg-raised px-4 py-8 text-center text-muted">
		<p>No recent activity found for this time period.</p>
	</div>
{:else}
	<div class="overflow-x-auto rounded-lg border border-line">
		<table class="min-w-full divide-y divide-line text-sm" data-testid="recent-activity">
			<thead class="bg-sunken text-left text-xs font-medium uppercase tracking-wide text-ink-soft">
				<tr>
					<th scope="col" class="px-3 py-2">Type</th>
					<th scope="col" class="px-3 py-2">Case ID</th>
					<th scope="col" class="px-3 py-2">Date</th>
					<th scope="col" class="px-3 py-2">Organisation</th>
					<th scope="col" class="px-3 py-2">Description</th>
					<th scope="col" class="px-3 py-2">Fine</th>
					<th scope="col" class="px-3 py-2"><span class="sr-only">Source</span></th>
				</tr>
			</thead>
			<tbody class="divide-y divide-line bg-raised text-ink">
				{#each data as row}
					<tr>
						<td class="px-3 py-2">
							<span
								class="inline-flex rounded-full px-2 py-1 text-xs font-semibold {row.is_case
									? 'bg-ok-soft text-ok-strong'
									: 'bg-brand-soft text-brand-strong'}"
							>
								{row.type}
							</span>
						</td>
						<td class="whitespace-nowrap px-3 py-2">{row.regulator_id || '—'}</td>
						<td class="whitespace-nowrap px-3 py-2">{formatDate(row.date)}</td>
						<td class="max-w-xs truncate px-3 py-2" title={row.organization}>
							{row.organization || '—'}
						</td>
						<td class="max-w-xs truncate px-3 py-2" title={row.description}>
							{row.description || '—'}
						</td>
						<td class="whitespace-nowrap px-3 py-2">{row.fine_amount || '—'}</td>
						<td class="px-3 py-2">
							{#if sourceUrl(row.agency_link)}
								<a
									href={sourceUrl(row.agency_link)}
									target="_blank"
									rel="noopener noreferrer"
									class="text-brand hover:text-brand-strong"
									aria-label="Open on the regulator's site"
								>
									<svg class="h-4 w-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
										<path
											stroke-linecap="round"
											stroke-linejoin="round"
											stroke-width="2"
											d="M10 6H6a2 2 0 00-2 2v10a2 2 0 002 2h10a2 2 0 002-2v-4M14 4h6m0 0v6m0-6L10 14"
										/>
									</svg>
								</a>
							{/if}
						</td>
					</tr>
				{/each}
			</tbody>
		</table>
	</div>
{/if}
