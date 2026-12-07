<script lang="ts">
	// Sertantai design kit: the theme switch (system, light, dark), remembered per
	// browser. Master: sertantai-hub devkit/design/ThemeToggle.svelte.
	import { onMount } from 'svelte';
	import { getTheme, setTheme, type Theme } from './theme';

	let current: Theme = $state('system');

	onMount(() => {
		current = getTheme();
	});

	const choices: { value: Theme; label: string; path: string }[] = [
		{
			value: 'system',
			label: 'System theme',
			path: 'M4 5h16v11H4zM9 20h6M12 16v4'
		},
		{
			value: 'light',
			label: 'Light theme',
			path: 'M12 4v2M12 18v2M4 12h2M18 12h2M6.3 6.3l1.4 1.4M16.3 16.3l1.4 1.4M6.3 17.7l1.4-1.4M16.3 7.7l1.4-1.4M12 8.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z'
		},
		{
			value: 'dark',
			label: 'Dark theme',
			path: 'M19 14.5A7.5 7.5 0 0 1 9.5 5a7.5 7.5 0 1 0 9.5 9.5z'
		}
	];

	function choose(value: Theme) {
		setTheme(value);
		current = value;
	}
</script>

<div role="group" aria-label="Theme" class="inline-flex rounded-md border border-line p-0.5">
	{#each choices as c (c.value)}
		<button
			type="button"
			aria-label={c.label}
			title={c.label}
			aria-pressed={current === c.value}
			onclick={() => choose(c.value)}
			class="rounded p-1 text-muted hover:text-ink aria-pressed:bg-sunken aria-pressed:text-ink"
		>
			<svg
				width="16"
				height="16"
				viewBox="0 0 24 24"
				fill="none"
				stroke="currentColor"
				stroke-width="1.8"
				stroke-linecap="round"
				stroke-linejoin="round"
				aria-hidden="true"
			>
				<path d={c.path} />
			</svg>
		</button>
	{/each}
</div>
