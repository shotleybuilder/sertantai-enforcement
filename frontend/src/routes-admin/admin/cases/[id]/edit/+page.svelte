<script lang="ts">
	import { routeParams } from '$lib/navigation/params';
	import { goto } from '$app/navigation';
	import { browser } from '$app/env';
	import { useCaseQuery, useUpdateCaseMutation } from '$lib/admin/query/cases-edit';

	const params = routeParams();

	// Get case ID from URL
	// Always set on this [id] route; the type allows undefined
	$: caseId = $params.id ?? '';

	// TanStack queries
	$: caseQuery = browser ? useCaseQuery(caseId) : null;
	const updateMutation = browser ? useUpdateCaseMutation() : null;

	// Case data
	$: caseRecord = $caseQuery?.data;

	// Form state
	let formData = {
		regulator_id: '',
		offence_result: '',
		offence_fine: null as number | null,
		offence_costs: null as number | null,
		offence_action_date: '',
		offence_hearing_date: '',
		offence_action_type: '',
		regulator_function: '',
		url: ''
	};

	// Update form data when case loads
	$: if (caseRecord) {
		formData = {
			regulator_id: caseRecord.regulator_id || '',
			offence_result: caseRecord.offence_result || '',
			offence_fine: caseRecord.offence_fine,
			offence_costs: caseRecord.offence_costs,
			offence_action_date: caseRecord.offence_action_date || '',
			offence_hearing_date: caseRecord.offence_hearing_date || '',
			offence_action_type: caseRecord.offence_action_type || '',
			regulator_function: caseRecord.regulator_function || '',
			url: caseRecord.url || ''
		};
	}

	// Save case
	function handleSave() {
		if (!confirm('Are you sure you want to save these changes?')) {
			return;
		}

		$updateMutation?.mutate(
			{ id: caseId, ...formData },
			{
				onSuccess: () => {
					alert('Case updated successfully');
					goto('/admin');
				},
				onError: (error) => {
					alert(`Failed to update case: ${error.message}`);
				}
			}
		);
	}

	// Cancel editing
	function handleCancel() {
		goto('/admin');
	}
</script>

<div class="min-h-screen bg-surface">
	<!-- Header -->
	<div class="bg-raised shadow">
		<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
			<div class="py-6">
				<div class="flex items-center justify-between">
					<div>
						<h1 class="text-3xl font-bold text-ink">Edit Case</h1>
						{#if caseRecord}
							<p class="mt-2 text-sm text-ink-soft">
								{caseRecord.regulator_id} - {caseRecord.offender?.name || 'Unknown offender'}
							</p>
						{/if}
					</div>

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
				</div>
			</div>
		</div>
	</div>

	<!-- Main Content -->
	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8">
		<!-- Loading State -->
		{#if !caseQuery || $caseQuery?.isLoading}
			<div class="text-center py-12">
				<div class="inline-block animate-spin rounded-full h-8 w-8 border-b-2 border-brand"></div>
				<p class="mt-2 text-sm text-muted">Loading case...</p>
			</div>
		{:else if $caseQuery?.isError}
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
							{$caseQuery?.error?.message || 'Failed to load case'}
						</p>
					</div>
				</div>
			</div>
		{:else if caseRecord}
			<form on:submit|preventDefault={handleSave} class="space-y-6">
				<!-- Basic Information -->
				<div class="bg-raised shadow overflow-hidden sm:rounded-lg">
					<div class="px-4 py-5 sm:px-6 border-b border-line">
						<h3 class="text-lg leading-6 font-medium text-ink">Basic Information</h3>
						<p class="mt-1 text-sm text-muted">Core case identification details</p>
					</div>
					<div class="px-4 py-5 sm:p-6">
						<div class="grid grid-cols-1 gap-6 sm:grid-cols-2">
							<div class="col-span-2">
								<label for="regulator_id" class="block text-sm font-medium text-ink-soft">
									Regulator ID <span class="text-danger">*</span>
								</label>
								<input
									type="text"
									id="regulator_id"
									bind:value={formData.regulator_id}
									required
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>

							<div class="col-span-2">
								<label for="url" class="block text-sm font-medium text-ink-soft"> URL </label>
								<input
									type="url"
									id="url"
									bind:value={formData.url}
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>
						</div>
					</div>
				</div>

				<!-- Offence Details -->
				<div class="bg-raised shadow overflow-hidden sm:rounded-lg">
					<div class="px-4 py-5 sm:px-6 border-b border-line">
						<h3 class="text-lg leading-6 font-medium text-ink">Offence Details</h3>
						<p class="mt-1 text-sm text-muted">Offence result and type information</p>
					</div>
					<div class="px-4 py-5 sm:p-6">
						<div class="grid grid-cols-1 gap-6 sm:grid-cols-2">
							<div class="col-span-2">
								<label for="offence_result" class="block text-sm font-medium text-ink-soft">
									Offence Result
								</label>
								<input
									type="text"
									id="offence_result"
									bind:value={formData.offence_result}
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>

							<div>
								<label for="offence_action_type" class="block text-sm font-medium text-ink-soft">
									Action Type
								</label>
								<input
									type="text"
									id="offence_action_type"
									bind:value={formData.offence_action_type}
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>

							<div>
								<label for="regulator_function" class="block text-sm font-medium text-ink-soft">
									Regulator Function
								</label>
								<input
									type="text"
									id="regulator_function"
									bind:value={formData.regulator_function}
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>
						</div>
					</div>
				</div>

				<!-- Financial Information -->
				<div class="bg-raised shadow overflow-hidden sm:rounded-lg">
					<div class="px-4 py-5 sm:px-6 border-b border-line">
						<h3 class="text-lg leading-6 font-medium text-ink">Financial Information</h3>
						<p class="mt-1 text-sm text-muted">Fines and costs associated with the case</p>
					</div>
					<div class="px-4 py-5 sm:p-6">
						<div class="grid grid-cols-1 gap-6 sm:grid-cols-2">
							<div>
								<label for="offence_fine" class="block text-sm font-medium text-ink-soft">
									Fine (£)
								</label>
								<input
									type="number"
									id="offence_fine"
									bind:value={formData.offence_fine}
									step="0.01"
									min="0"
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>

							<div>
								<label for="offence_costs" class="block text-sm font-medium text-ink-soft">
									Costs (£)
								</label>
								<input
									type="number"
									id="offence_costs"
									bind:value={formData.offence_costs}
									step="0.01"
									min="0"
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>
						</div>
					</div>
				</div>

				<!-- Date Information -->
				<div class="bg-raised shadow overflow-hidden sm:rounded-lg">
					<div class="px-4 py-5 sm:px-6 border-b border-line">
						<h3 class="text-lg leading-6 font-medium text-ink">Important Dates</h3>
						<p class="mt-1 text-sm text-muted">Action and hearing dates</p>
					</div>
					<div class="px-4 py-5 sm:p-6">
						<div class="grid grid-cols-1 gap-6 sm:grid-cols-2">
							<div>
								<label for="offence_action_date" class="block text-sm font-medium text-ink-soft">
									Action Date
								</label>
								<input
									type="date"
									id="offence_action_date"
									bind:value={formData.offence_action_date}
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>

							<div>
								<label for="offence_hearing_date" class="block text-sm font-medium text-ink-soft">
									Hearing Date
								</label>
								<input
									type="date"
									id="offence_hearing_date"
									bind:value={formData.offence_hearing_date}
									class="mt-1 block w-full border-line-strong rounded-md shadow-sm focus:ring-focus focus:border-focus sm:text-sm"
								/>
							</div>
						</div>
					</div>
				</div>

				<!-- Read-Only Related Information -->
				<div class="bg-raised shadow overflow-hidden sm:rounded-lg">
					<div class="px-4 py-5 sm:px-6 border-b border-line">
						<h3 class="text-lg leading-6 font-medium text-ink">Related Information</h3>
						<p class="mt-1 text-sm text-muted">Read-only associated data</p>
					</div>
					<div class="px-4 py-5 sm:p-6">
						<dl class="grid grid-cols-1 gap-6 sm:grid-cols-2">
							<div>
								<dt class="text-sm font-medium text-muted">Agency</dt>
								<dd class="mt-1 text-sm text-ink">
									{caseRecord.agency?.name || 'Not assigned'}
								</dd>
							</div>
							<div>
								<dt class="text-sm font-medium text-muted">Offender</dt>
								<dd class="mt-1 text-sm text-ink">
									{caseRecord.offender?.name || 'Not assigned'}
								</dd>
							</div>
						</dl>
					</div>
				</div>

				<!-- Action Buttons -->
				<div class="flex items-center justify-end space-x-4">
					<button
						type="button"
						on:click={handleCancel}
						class="px-6 py-2 border border-line-strong text-sm font-medium rounded-md text-ink-soft bg-raised hover:bg-sunken"
					>
						Cancel
					</button>
					<button
						type="submit"
						disabled={$updateMutation?.isPending}
						class="px-6 py-2 border border-transparent text-sm font-medium rounded-md text-on-solid bg-brand hover:bg-brand-strong disabled:opacity-50"
					>
						{$updateMutation?.isPending ? 'Saving...' : 'Save Changes'}
					</button>
				</div>
			</form>
		{/if}
	</div>
</div>
