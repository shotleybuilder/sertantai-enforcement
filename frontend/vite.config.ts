import adapter from '@sveltejs/adapter-static';
import { sveltekit } from '@sveltejs/kit/vite';
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';
import tailwindcss from '@tailwindcss/vite';
import { mdsvex } from 'mdsvex';
import { defineConfig } from 'vite';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

// Release version (bumped with mix.exs by scripts/deployment/release.sh), tagged
// on every error report (src/lib/errorTracking).
const { version } = JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8'));

// Two apps from one tree (admin-production-split.md §4.7). APP_ROLE picks one at
// build time: `tenant` (the default) is the public and tenant site, prerendered;
// `admin` is the admin SPA, built from src/routes-admin with its own output dirs.
const role = process.env.APP_ROLE === 'admin' ? 'admin' : 'tenant';
if (process.env.APP_ROLE && process.env.APP_ROLE !== role) {
	throw new Error(`APP_ROLE must be "tenant" or "admin", got "${process.env.APP_ROLE}"`);
}
const out = role === 'admin' ? 'build-admin' : 'build';

export default defineConfig({
	// One cache per role: Vite 8 locks a second dev server out of the same
	// cacheDir, and the tenant (5174) and admin (5179) servers run side by side.
	cacheDir: role === 'admin' ? 'node_modules/.vite-admin' : 'node_modules/.vite',
	plugins: [
		tailwindcss(),
		// SvelteKit 3 takes its config here; svelte.config.js is no longer read.
		sveltekit({
			extensions: ['.svelte', '.md'],
			preprocess: [
				vitePreprocess(),
				mdsvex({
					extensions: ['.md'],
					layout: {
						markdown: fileURLToPath(new URL('./src/lib/layouts/markdown.svelte', import.meta.url)),
						// The fleet help kit (hub devkit/help/README.md §2): every /help page.
						help: fileURLToPath(
							new URL('./src/lib/sertantai/help/HelpPage.svelte', import.meta.url)
						)
					}
				})
			],
			// Kit 3 replaced $lib with #lib; keep $lib, as the hub does.
			alias: { $lib: 'src/lib' },
			...(role === 'admin' && {
				outDir: '.svelte-kit-admin',
				files: { routes: 'src/routes-admin', assets: 'static-admin' }
			}),
			adapter: adapter({
				pages: out,
				assets: out,
				fallback: '200.html',
				precompress: false,
				strict: true
			}),
			prerender: {
				// Every prerender HTTP error fails the build (the favicon is now
				// the design kit's /favicon.svg, which exists).
				handleHttpError: ({ message }) => {
					throw new Error(message);
				}
			}
		})
	],
	define: {
		__APP_VERSION__: JSON.stringify(version)
	},
	server: {
		host: '0.0.0.0',
		port: 5174
	},
	ssr: {
		noExternal: ['@tanstack/svelte-query']
	},
	// Source maps for GlitchTip, with no sourceMappingURL comment (the hub's pattern):
	// build-frontend.sh stamps the tenant build with debug IDs, moves the maps out of
	// build/ and uploads them. The admin build (in the admin image) emits none.
	build: {
		sourcemap: role === 'admin' ? false : 'hidden'
	}
});
