<script lang="ts">
	import PageShell from '$lib/sertantai/PageShell.svelte';
	import PageHeader from '$lib/sertantai/PageHeader.svelte';
	import PageMeta from '$lib/components/PageMeta.svelte';

	let formData = {
		name: '',
		email: '',
		subject: '',
		message: ''
	};

	let formStatus: 'idle' | 'submitting' | 'success' | 'error' = 'idle';
	let formMessage = '';

	function handleSubmit(event: Event) {
		event.preventDefault();
		formStatus = 'submitting';

		// Simulate form submission (in real app, this would send to backend)
		setTimeout(() => {
			formStatus = 'success';
			formMessage = "Thank you for your message. We'll get back to you soon!";

			// Reset form
			formData = {
				name: '',
				email: '',
				subject: '',
				message: ''
			};
		}, 1000);
	}
</script>

<PageMeta path="/contact" />

<!-- Main Content -->
<PageShell width="narrow">
	<PageHeader title="Contact Us" />
	<div class="bg-raised shadow rounded-lg p-8">
		<div class="prose prose-lg text-ink-soft mb-8">
			<p>
				We'd love to hear from you. Get in touch with us for support, feedback, or general
				inquiries.
			</p>
		</div>

		<div class="grid md:grid-cols-2 gap-8">
			<!-- Contact Form -->
			<div>
				<h2 class="text-2xl font-semibold text-ink mb-4">Send us a message</h2>

				<form onsubmit={handleSubmit} class="space-y-4">
					<div>
						<label for="name" class="block text-sm font-medium text-ink-soft mb-1"> Name * </label>
						<input
							type="text"
							id="name"
							name="name"
							required
							bind:value={formData.name}
							class="w-full px-3 py-2 border border-line-strong rounded-md shadow-sm focus:outline-none focus:ring-2 focus:ring-focus focus:border-focus"
						/>
					</div>

					<div>
						<label for="email" class="block text-sm font-medium text-ink-soft mb-1">
							Email *
						</label>
						<input
							type="email"
							id="email"
							name="email"
							required
							bind:value={formData.email}
							class="w-full px-3 py-2 border border-line-strong rounded-md shadow-sm focus:outline-none focus:ring-2 focus:ring-focus focus:border-focus"
						/>
					</div>

					<div>
						<label for="subject" class="block text-sm font-medium text-ink-soft mb-1">
							Subject *
						</label>
						<select
							id="subject"
							name="subject"
							required
							bind:value={formData.subject}
							class="w-full px-3 py-2 border border-line-strong rounded-md shadow-sm focus:outline-none focus:ring-2 focus:ring-focus focus:border-focus"
						>
							<option value="">Select a subject</option>
							<option value="support">Technical Support</option>
							<option value="data">Data Inquiry</option>
							<option value="feature">Feature Request</option>
							<option value="api">API Access</option>
							<option value="partnership">Partnership</option>
							<option value="other">Other</option>
						</select>
					</div>

					<div>
						<label for="message" class="block text-sm font-medium text-ink-soft mb-1">
							Message *
						</label>
						<textarea
							id="message"
							name="message"
							rows={5}
							required
							bind:value={formData.message}
							class="w-full px-3 py-2 border border-line-strong rounded-md shadow-sm focus:outline-none focus:ring-2 focus:ring-focus focus:border-focus"
							placeholder="Please provide details about your inquiry..."></textarea>
					</div>

					<button
						type="submit"
						disabled={formStatus === 'submitting'}
						class="w-full bg-brand text-on-solid px-4 py-2 rounded-md hover:bg-brand-strong focus:outline-none focus:ring-2 focus:ring-focus focus:ring-offset-2 transition-colors duration-200 disabled:opacity-50"
					>
						{formStatus === 'submitting' ? 'Sending...' : 'Send Message'}
					</button>
				</form>

				{#if formStatus === 'success'}
					<div class="mt-4 p-3 bg-ok-soft border border-ok-soft rounded-md">
						<p class="text-sm text-ok-strong">{formMessage}</p>
					</div>
				{/if}

				<div class="mt-4 p-3 bg-warn-soft border border-warn-soft rounded-md">
					<p class="text-sm text-warn-strong flex items-start">
						<svg
							class="inline h-4 w-4 mr-1 mt-0.5 flex-shrink-0"
							fill="currentColor"
							viewBox="0 0 20 20"
						>
							<path
								fill-rule="evenodd"
								d="M8.257 3.099c.765-1.36 2.722-1.36 3.486 0l5.58 9.92c.75 1.334-.213 2.98-1.742 2.98H4.42c-1.53 0-2.493-1.646-1.743-2.98l5.58-9.92zM11 13a1 1 0 11-2 0 1 1 0 012 0zm-1-8a1 1 0 00-1 1v3a1 1 0 002 0V6a1 1 0 00-1-1z"
								clip-rule="evenodd"
							/>
						</svg>
						Contact form is currently under development. Please use the email contact below.
					</p>
				</div>
			</div>

			<!-- Contact Information -->
			<div>
				<h2 class="text-2xl font-semibold text-ink mb-4">Get in touch</h2>

				<div class="space-y-6">
					<div class="flex items-start">
						<div class="flex-shrink-0">
							<svg class="h-6 w-6 text-brand" fill="none" stroke="currentColor" viewBox="0 0 24 24">
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M3 8l7.89 7.89a1 1 0 001.41 0L21 7M5 19h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z"
								/>
							</svg>
						</div>
						<div class="ml-3">
							<h3 class="text-lg font-medium text-ink">Email</h3>
							<p class="text-ink-soft">jason@sertantai.com</p>
							<p class="text-sm text-muted mt-1">We typically respond within 24 hours</p>
						</div>
					</div>

					<div class="flex items-start">
						<div class="flex-shrink-0">
							<svg class="h-6 w-6 text-brand" fill="none" stroke="currentColor" viewBox="0 0 24 24">
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M17.657 16.657L13.414 20.9a1.998 1.998 0 01-2.827 0l-4.244-4.243a8 8 0 1111.314 0z"
								/>
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M15 11a3 3 0 11-6 0 3 3 0 016 0z"
								/>
							</svg>
						</div>
						<div class="ml-3">
							<h3 class="text-lg font-medium text-ink">Location</h3>
							<p class="text-ink-soft">United Kingdom</p>
							<p class="text-sm text-muted mt-1">Remote-first organization</p>
						</div>
					</div>

					<div class="flex items-start">
						<div class="flex-shrink-0">
							<svg class="h-6 w-6 text-brand" fill="none" stroke="currentColor" viewBox="0 0 24 24">
								<path
									stroke-linecap="round"
									stroke-linejoin="round"
									stroke-width="2"
									d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z"
								/>
							</svg>
						</div>
						<div class="ml-3">
							<h3 class="text-lg font-medium text-ink">Response Time</h3>
							<p class="text-ink-soft">Business hours: 9 AM - 6 PM GMT</p>
							<p class="text-sm text-muted mt-1">Monday to Friday</p>
						</div>
					</div>
				</div>

				<div class="mt-8 p-4 bg-brand-soft rounded-lg">
					<h3 class="font-medium text-brand-strong mb-2">Need immediate help?</h3>
					<p class="text-sm text-brand-strong mb-3">
						Check our <a href="/support" class="underline hover:text-brand-strong">Support page</a>
						for frequently asked questions and troubleshooting guides.
					</p>
					<p class="text-sm text-brand-strong">
						For technical documentation, visit our
						<a href="/docs" class="underline hover:text-brand-strong">Documentation</a> section.
					</p>
				</div>
			</div>
		</div>

		<!-- Response Times -->
		<div class="border-t border-line pt-6 mt-8">
			<h2 class="text-2xl font-semibold text-ink mb-4">About Response Times</h2>
			<div class="grid sm:grid-cols-2 gap-4 text-sm">
				<div class="bg-ok-soft border border-ok-soft rounded-md p-3">
					<h4 class="font-medium text-ok-strong">Technical Support</h4>
					<p class="text-ok-strong">Within 24 hours</p>
				</div>
				<div class="bg-brand-soft border border-brand-soft rounded-md p-3">
					<h4 class="font-medium text-brand-strong">General Inquiries</h4>
					<p class="text-brand-strong">Within 2-3 business days</p>
				</div>
				<div class="bg-info-soft border border-info-soft rounded-md p-3">
					<h4 class="font-medium text-info-strong">Partnership Requests</h4>
					<p class="text-info-strong">Within 1 week</p>
				</div>
				<div class="bg-warn-soft border border-warn-soft rounded-md p-3">
					<h4 class="font-medium text-warn-strong">Feature Requests</h4>
					<p class="text-warn-strong">Acknowledged within 48 hours</p>
				</div>
			</div>
		</div>
	</div>
</PageShell>
