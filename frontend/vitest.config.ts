import { defineConfig } from 'vitest/config';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { svelteTesting } from '@testing-library/svelte/vite';
import path from 'path';

export default defineConfig({
	// svelteTesting: Svelte 5's browser build (mount) and auto-cleanup in jsdom
	plugins: [svelte(), svelteTesting()],
	test: {
		environment: 'jsdom',
		globals: true,
		setupFiles: ['./tests/setup.ts'],
		include: ['src/**/*.{test,spec}.{js,ts}'],
		coverage: {
			provider: 'v8',
			reporter: ['text', 'json', 'html'],
			exclude: [
				'node_modules/',
				'tests/',
				'**/*.d.ts',
				'**/*.config.*',
				'**/mockData',
				'**/.svelte-kit/**'
			]
		},
		pool: 'forks',
		// Node 25+ has its own localStorage global (undefined without
		// --localstorage-file), which hides jsdom's under Vitest 4. The design
		// kit's theme tests need jsdom's (the hub, on Vitest 5, doesn't).
		execArgv: ['--no-experimental-webstorage']
	},
	resolve: {
		alias: {
			$lib: path.resolve('./src/lib'),
			// before $app, which would otherwise take it
			'$app/env/public': path.resolve('./tests/mocks/env-public.ts'),
			$app: path.resolve('./node_modules/@sveltejs/kit/src/runtime/app')
		}
	}
});
