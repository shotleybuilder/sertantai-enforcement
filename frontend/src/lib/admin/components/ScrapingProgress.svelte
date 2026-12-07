<script lang="ts">
	import type { ScrapingProgress, ScrapingPhase } from '$lib/types/scraping';

	export let progress: ScrapingProgress;

	const phaseLabels: Record<ScrapingPhase, string> = {
		idle: 'Idle',
		scraping_pages: 'Scraping Pages',
		filtering: 'Filtering Records',
		processing_records: 'Processing Records',
		saving: 'Saving to Database',
		completed: 'Completed',
		failed: 'Failed'
	};

	const phaseColors: Record<ScrapingPhase, string> = {
		idle: 'bg-sunken text-ink',
		scraping_pages: 'bg-brand-soft text-brand-strong',
		filtering: 'bg-warn-soft text-warn-strong',
		processing_records: 'bg-info-soft text-info-strong',
		saving: 'bg-brand-soft text-brand-strong',
		completed: 'bg-ok-soft text-ok-strong',
		failed: 'bg-danger-soft text-danger-strong'
	};

	$: isActive = !['idle', 'completed', 'failed'].includes(progress.phase);
</script>

<div class="bg-raised shadow-sm rounded-lg border border-line">
	<div class="px-4 py-3 border-b border-line flex items-center justify-between">
		<h2 class="text-base font-semibold text-ink">Scraping Progress</h2>
		<span
			class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-medium {phaseColors[
				progress.phase
			]}"
		>
			{#if isActive}
				<svg class="animate-spin -ml-0.5 mr-1.5 h-3 w-3" fill="none" viewBox="0 0 24 24">
					<circle
						class="opacity-25"
						cx="12"
						cy="12"
						r="10"
						stroke="currentColor"
						stroke-width="4"
					/>
					<path
						class="opacity-75"
						fill="currentColor"
						d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4zm2 5.291A7.962 7.962 0 014 12H0c0 3.042 1.135 5.824 3 7.938l3-2.647z"
					/>
				</svg>
			{/if}
			{phaseLabels[progress.phase]}
		</span>
	</div>

	<div class="p-4">
		<!-- Phase 1: Scraping Pages -->
		{#if progress.phase === 'scraping_pages'}
			<div class="mb-4">
				<div class="flex justify-between text-sm mb-1.5">
					<span class="text-ink-soft">Pages Scraped</span>
					<span class="font-medium text-ink">
						{progress.pagesScraped} / {progress.totalPages}
					</span>
				</div>
				<div class="w-full bg-line rounded-full h-1.5">
					<div
						class="bg-brand h-1.5 rounded-full transition-all duration-300"
						style="width: {(progress.pagesScraped / progress.totalPages) * 100}%"
					></div>
				</div>
			</div>
		{/if}

		<!-- Phase 2: Filtering -->
		{#if progress.phase === 'filtering'}
			<div class="space-y-2 mb-4">
				<div class="flex justify-between text-sm">
					<span class="text-ink-soft">Records Found</span>
					<span class="font-medium text-ink">{progress.recordsFound}</span>
				</div>
				<div class="flex justify-between text-sm">
					<span class="text-ink-soft">Existing (Skip)</span>
					<span class="font-medium text-muted">{progress.recordsExisting}</span>
				</div>
				<div class="flex justify-between text-sm">
					<span class="text-ink-soft">To Process</span>
					<span class="font-medium text-brand">{progress.recordsToProcess}</span>
				</div>
			</div>
		{/if}

		<!-- Phase 3: Processing Records -->
		{#if progress.phase === 'processing_records'}
			<div class="mb-4">
				<div class="flex justify-between text-sm mb-1.5">
					<span class="text-ink-soft">Records Processed</span>
					<span class="font-medium text-ink">
						{progress.recordsProcessed} / {progress.recordsToProcess}
					</span>
				</div>
				<div class="w-full bg-line rounded-full h-1.5">
					<div
						class="bg-info h-1.5 rounded-full transition-all duration-300"
						style="width: {progress.recordsToProcess > 0
							? (progress.recordsProcessed / progress.recordsToProcess) * 100
							: 0}%"
					></div>
				</div>
			</div>
		{/if}

		<!-- Summary Stats (Always Visible) -->
		<div class="grid grid-cols-4 gap-3">
			<div class="bg-surface rounded-lg p-3">
				<div class="text-xs text-ink-soft mb-0.5">Created</div>
				<div class="text-xl font-bold text-ok">{progress.recordsCreated}</div>
			</div>

			<div class="bg-surface rounded-lg p-3">
				<div class="text-xs text-ink-soft mb-0.5">Updated</div>
				<div class="text-xl font-bold text-brand">{progress.recordsUpdated}</div>
			</div>

			<div class="bg-surface rounded-lg p-3">
				<div class="text-xs text-ink-soft mb-0.5">Skipped</div>
				<div class="text-xl font-bold text-muted">{progress.recordsExisting}</div>
			</div>

			<div class="bg-surface rounded-lg p-3">
				<div class="text-xs text-ink-soft mb-0.5">Errors</div>
				<div class="text-xl font-bold text-danger">{progress.errorsCount}</div>
			</div>
		</div>
	</div>
</div>
