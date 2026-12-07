<script lang="ts">
	import { browser } from '$app/env';
	import { useAgenciesQuery } from '$lib/query/agencies';
	import { useDeleteAgencyMutation } from '$lib/admin/query/agencies';

	// TanStack Query for agencies data (only in browser, not SSR)
	const agenciesQuery = browser ? useAgenciesQuery() : null;
	const deleteMutation = browser ? useDeleteAgencyMutation() : null;

	// Delete handler
	function handleDelete(id: string) {
		if (confirm('Are you sure you want to delete this agency? This action cannot be undone.')) {
			$deleteMutation?.mutate(id);
		}
	}
</script>

<div class="min-h-screen bg-surface">
	<!-- Header -->
	<div class="bg-raised shadow">
		<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
			<div class="py-6">
				<div class="flex items-center justify-between">
					<div>
						<h1 class="text-3xl font-bold text-ink">Agency Management</h1>
						<p class="mt-2 text-sm text-ink-soft">
							Manage Enforcement Agencies
							{#if $agenciesQuery?.data}
								· {$agenciesQuery?.data.length}
								{$agenciesQuery?.data.length === 1 ? 'agency' : 'agencies'}
							{:else}
								· No agencies found
							{/if}
						</p>
					</div>

					<div class="flex space-x-3">
						<!-- Back to Dashboard Button -->
						<a
							href="/admin"
							class="inline-flex items-center px-4 py-2 border border-line-strong text-sm font-medium rounded-md text-ink-soft bg-raised hover:bg-sunken focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-focus"
						>
							<svg class="h-4 w-4 mr-2" fill="none" stroke="currentColor" viewBox="0 0 24 24">
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M10 19l-7-7m0 0l7-7m-7 7h18"
								/>
							</svg>
							Back to Dashboard
						</a>

						<!-- Create New Agency Button -->
						<a
							href="/admin/agencies/new"
							class="inline-flex items-center px-4 py-2 border border-transparent text-sm font-medium rounded-md text-on-solid bg-brand hover:bg-brand-strong focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-focus"
						>
							<svg class="h-4 w-4 mr-2" fill="none" stroke="currentColor" viewBox="0 0 24 24">
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M12 4v16m8-8H4"
								/>
							</svg>
							New Agency
						</a>
					</div>
				</div>
			</div>
		</div>
	</div>

	<!-- Main Content -->
	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8">
		<!-- Loading State -->
		{#if !agenciesQuery || $agenciesQuery?.isLoading}
			<div class="text-center py-12">
				<div class="inline-block animate-spin rounded-full h-8 w-8 border-b-2 border-brand"></div>
				<p class="mt-2 text-sm text-muted">Loading agencies...</p>
			</div>
		{:else}
			<!-- Agencies Table -->
			<div class="bg-raised shadow overflow-hidden sm:rounded-md">
				<div class="px-4 py-5 sm:p-6">
					{#if $agenciesQuery?.data && $agenciesQuery?.data.length > 0}
						<div class="overflow-x-auto">
							<table class="min-w-full divide-y divide-line">
								<thead class="bg-surface">
									<tr>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											ID
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Code
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Name
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Base URL
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Enabled
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Inserted At
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Updated At
										</th>
										<th scope="col" class="relative px-6 py-3">
											<span class="sr-only">Actions</span>
										</th>
									</tr>
								</thead>

								<tbody class="bg-raised divide-y divide-line">
									{#each $agenciesQuery?.data as agency}
										<tr class="hover:bg-sunken">
											<td class="px-6 py-4 whitespace-nowrap text-sm font-mono text-muted">
												{agency.id.slice(0, 8)}...
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm font-medium text-ink">
												<span
													class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-medium bg-brand-soft text-brand-strong"
												>
													{agency.code.toUpperCase()}
												</span>
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
												{agency.name}
											</td>

											<td class="px-6 py-4 text-sm text-ink">
												{#if agency.base_url}
													<a
														href={agency.base_url}
														target="_blank"
														rel="noopener noreferrer"
														class="text-brand hover:text-brand underline"
													>
														{agency.base_url}
													</a>
												{:else}
													<span class="text-muted">—</span>
												{/if}
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
												{#if agency.enabled}
													<span
														class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-medium bg-ok-soft text-ok-strong"
													>
														Yes
													</span>
												{:else}
													<span
														class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-medium bg-danger-soft text-danger-strong"
													>
														No
													</span>
												{/if}
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm text-muted">
												{new Date(agency.inserted_at)
													.toLocaleString('en-GB', {
														year: 'numeric',
														month: '2-digit',
														day: '2-digit',
														hour: '2-digit',
														minute: '2-digit'
													})
													.replace(',', '')}
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm text-muted">
												{new Date(agency.updated_at)
													.toLocaleString('en-GB', {
														year: 'numeric',
														month: '2-digit',
														day: '2-digit',
														hour: '2-digit',
														minute: '2-digit'
													})
													.replace(',', '')}
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-right text-sm font-medium">
												<div class="flex items-center space-x-2">
													<a
														href="/admin/agencies/{agency.id}/edit"
														class="text-ok hover:text-ok-strong"
														title="Edit agency"
													>
														<svg
															class="h-4 w-4"
															fill="none"
															stroke="currentColor"
															viewBox="0 0 24 24"
														>
															<path
																stroke-linecap="round"
																stroke-linejoin="round"
																stroke-width="2"
																d="M15.232 5.232l3.536 3.536m-2.036-5.036a2.5 2.5 0 113.536 3.536L6.5 21.036H3v-3.572L16.732 3.732z"
															/>
														</svg>
													</a>

													<button
														on:click={() => handleDelete(agency.id)}
														class="text-danger hover:text-danger-strong"
														title="Delete agency"
													>
														<svg
															class="h-4 w-4"
															fill="none"
															stroke="currentColor"
															viewBox="0 0 24 24"
														>
															<path
																stroke-linecap="round"
																stroke-linejoin="round"
																stroke-width="2"
																d="M19 7l-.867 12.142A2 2 0 0116.138 21H7.862a2 2 0 01-1.995-1.858L5 7m5 4v6m4-6v6m1-10V4a1 1 0 00-1-1h-4a1 1 0 00-1 1v3M4 7h16"
															/>
														</svg>
													</button>
												</div>
											</td>
										</tr>
									{/each}
								</tbody>
							</table>
						</div>
					{:else}
						<!-- Empty State -->
						<div class="text-center py-12">
							<svg
								class="mx-auto h-12 w-12 text-muted"
								fill="none"
								stroke="currentColor"
								viewBox="0 0 24 24"
							>
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16m14 0h2m-2 0h-5m-9 0H3m2 0h5M9 7h1m-1 4h1m4-4h1m-1 4h1m-5 10v-5a1 1 0 011-1h2a1 1 0 011 1v5m-4 0h4"
								/>
							</svg>
							<h3 class="mt-2 text-sm font-medium text-ink">No agencies found</h3>
							<p class="mt-1 text-sm text-muted">
								Get started by creating a new enforcement agency.
							</p>
							<div class="mt-6">
								<a
									href="/admin/agencies/new"
									class="inline-flex items-center px-4 py-2 border border-transparent shadow-sm text-sm font-medium rounded-md text-on-solid bg-brand hover:bg-brand-strong focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-focus"
								>
									<svg class="h-4 w-4 mr-2" fill="none" stroke="currentColor" viewBox="0 0 24 24">
										<path
											stroke-linecap="round"
											stroke-linejoin="round"
											stroke-width="2"
											d="M12 4v16m8-8H4"
										/>
									</svg>
									New Agency
								</a>
							</div>
						</div>
					{/if}
				</div>
			</div>
		{/if}
	</div>
</div>
