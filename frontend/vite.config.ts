import { sveltekit } from '@sveltejs/kit/vite';
import { defineConfig } from 'vite';
import { readFileSync } from 'node:fs';

// Release version (bumped with mix.exs by scripts/deployment/release.sh), tagged
// on every error report (src/lib/errorTracking).
const { version } = JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8'));

export default defineConfig({
	plugins: [sveltekit()],
	define: {
		__APP_VERSION__: JSON.stringify(version)
	},
	server: {
		host: '0.0.0.0',
		port: 5174
	},
	ssr: {
		noExternal: ['@tanstack/svelte-query', '@tanstack/svelte-table']
	}
});
