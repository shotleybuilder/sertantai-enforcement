<script lang="ts">
	import { browser } from '$app/env';
	import {
		useScrapingConfigsQuery,
		useDeleteScrapingConfigMutation
	} from '$lib/admin/query/scraping-configs';

	// TanStack Query for scraping configs
	const scrapingConfigsQuery = browser ? useScrapingConfigsQuery() : null;
	const deleteMutation = browser ? useDeleteScrapingConfigMutation() : null;

	// Delete handler
	function handleDelete(id: string, name: string) {
		if (
			confirm(
				`Are you sure you want to delete the configuration "${name}"? This action cannot be undone.`
			)
		) {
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
						<nav class="flex" aria-label="Breadcrumb">
							<ol class="flex items-center space-x-4">
								<li>
									<div>
										<a href="/admin/config" class="text-muted hover:text-muted">
											<svg
												class="flex-shrink-0 h-5 w-5"
												fill="none"
												stroke="currentColor"
												viewBox="0 0 24 24"
											>
												<path
													stroke-linecap="round"
													stroke-linejoin="round"
													stroke-width="2"
													d="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z"
												/>
												<path
													stroke-linecap="round"
													stroke-linejoin="round"
													stroke-width="2"
													d="M15 12a3 3 0 11-6 0 3 3 0 016 0z"
												/>
											</svg>
											<span class="sr-only">Configuration</span>
										</a>
									</div>
								</li>
								<li>
									<div class="flex items-center">
										<svg
											class="flex-shrink-0 h-5 w-5 text-muted"
											fill="none"
											stroke="currentColor"
											viewBox="0 0 24 24"
										>
											<path
												stroke-linecap="round"
												stroke-linejoin="round"
												stroke-width="2"
												d="M9 5l7 7-7 7"
											/>
										</svg>
										<span class="ml-4 text-sm font-medium text-muted">
											Scraping Configurations
										</span>
									</div>
								</li>
							</ol>
						</nav>
						<h1 class="mt-2 text-3xl font-bold text-ink">Scraping Configurations</h1>
						<p class="mt-1 text-sm text-muted">
							Manage scraping behavior, rate limits, and schedules
							{#if $scrapingConfigsQuery?.data}
								· {$scrapingConfigsQuery?.data.length}
								{$scrapingConfigsQuery?.data.length === 1 ? 'profile' : 'profiles'}
							{/if}
						</p>
					</div>

					<div class="flex space-x-3">
						<a
							href="/admin/config"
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
							Back to Config
						</a>

						<a
							href="/admin/config/scraping/new"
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
							New Configuration
						</a>
					</div>
				</div>
			</div>
		</div>
	</div>

	<!-- Main Content -->
	<div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8">
		<!-- Loading State -->
		{#if !scrapingConfigsQuery || $scrapingConfigsQuery?.isLoading}
			<div class="text-center py-12">
				<div class="inline-block animate-spin rounded-full h-8 w-8 border-b-2 border-brand"></div>
				<p class="mt-2 text-sm text-muted">Loading configurations...</p>
			</div>
		{:else if $scrapingConfigsQuery?.isError}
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
						<h3 class="text-sm font-medium text-danger-strong">Error Loading Configurations</h3>
						<div class="mt-2 text-sm text-danger-strong">
							<p>
								{$scrapingConfigsQuery?.error?.message || 'Failed to load scraping configurations'}
							</p>
						</div>
					</div>
				</div>
			</div>
		{:else}
			<!-- Configurations Table -->
			<div class="bg-raised shadow overflow-hidden sm:rounded-md">
				<div class="px-4 py-5 sm:p-6">
					{#if $scrapingConfigsQuery?.data && $scrapingConfigsQuery?.data.length > 0}
						<div class="overflow-x-auto">
							<table class="min-w-full divide-y divide-line">
								<thead class="bg-surface">
									<tr>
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
											Status
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											HSE Database
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Rate Limit
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Max Pages
										</th>
										<th
											scope="col"
											class="px-6 py-3 text-left text-xs font-medium text-muted uppercase tracking-wider"
										>
											Features
										</th>
										<th scope="col" class="relative px-6 py-3">
											<span class="sr-only">Actions</span>
										</th>
									</tr>
								</thead>

								<tbody class="bg-raised divide-y divide-line">
									{#each $scrapingConfigsQuery?.data as config}
										<tr class="hover:bg-sunken">
											<td class="px-6 py-4 text-sm text-ink">
												<div>
													<div class="font-medium">{config.name}</div>
													{#if config.description}
														<div class="text-muted text-xs mt-1">{config.description}</div>
													{/if}
												</div>
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm">
												{#if config.is_active}
													<span
														class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-medium bg-ok-soft text-ok-strong"
													>
														Active
													</span>
												{:else}
													<span
														class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-medium bg-sunken text-ink"
													>
														Inactive
													</span>
												{/if}
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
												<span
													class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-medium bg-brand-soft text-brand-strong"
												>
													{config.hse_database}
												</span>
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
												{config.requests_per_minute}/min
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-sm text-ink">
												{config.max_pages_per_session}
											</td>

											<td class="px-6 py-4 text-sm text-muted">
												<div class="flex flex-col space-y-1">
													{#if config.scheduled_scraping_enabled}
														<span class="inline-flex items-center text-xs text-ok-strong">
															<svg class="h-3 w-3 mr-1" fill="currentColor" viewBox="0 0 20 20">
																<path
																	fill-rule="evenodd"
																	d="M10 18a8 8 0 100-16 8 8 0 000 16zm3.707-9.293a1 1 0 00-1.414-1.414L9 10.586 7.707 9.293a1 1 0 00-1.414 1.414l2 2a1 1 0 001.414 0l4-4z"
																	clip-rule="evenodd"
																/>
															</svg>
															Scheduled
														</span>
													{/if}
													{#if config.manual_scraping_enabled}
														<span class="inline-flex items-center text-xs text-ok-strong">
															<svg class="h-3 w-3 mr-1" fill="currentColor" viewBox="0 0 20 20">
																<path
																	fill-rule="evenodd"
																	d="M10 18a8 8 0 100-16 8 8 0 000 16zm3.707-9.293a1 1 0 00-1.414-1.414L9 10.586 7.707 9.293a1 1 0 00-1.414 1.414l2 2a1 1 0 001.414 0l4-4z"
																	clip-rule="evenodd"
																/>
															</svg>
															Manual
														</span>
													{/if}
												</div>
											</td>

											<td class="px-6 py-4 whitespace-nowrap text-right text-sm font-medium">
												<div class="flex items-center justify-end space-x-2">
													<a
														href="/admin/config/scraping/{config.id}/edit"
														class="text-ok hover:text-ok-strong"
														title="Edit configuration"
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
														on:click={() => handleDelete(config.id, config.name)}
														class="text-danger hover:text-danger-strong"
														title="Delete configuration"
														disabled={config.is_active}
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
									d="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z"
								/>
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M15 12a3 3 0 11-6 0 3 3 0 016 0z"
								/>
							</svg>
							<h3 class="mt-2 text-sm font-medium text-ink">No configurations found</h3>
							<p class="mt-1 text-sm text-muted">
								Get started by creating a new scraping configuration profile.
							</p>
							<div class="mt-6">
								<a
									href="/admin/config/scraping/new"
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
									New Configuration
								</a>
							</div>
						</div>
					{/if}
				</div>
			</div>
		{/if}
	</div>
</div>
