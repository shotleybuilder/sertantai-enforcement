import adapter from '@sveltejs/adapter-static';
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';
import { mdsvex } from 'mdsvex';

import { fileURLToPath } from 'url';
import { dirname, resolve } from 'path';

const __dirname = dirname(fileURLToPath(import.meta.url));

// Two apps from one tree (admin-production-split.md §4.7). APP_ROLE picks one at
// build time: `tenant` (the default) is the public and tenant site, prerendered;
// `admin` is the admin SPA, built from src/routes-admin with its own output dirs.
const role = process.env.APP_ROLE === 'admin' ? 'admin' : 'tenant';
if (process.env.APP_ROLE && process.env.APP_ROLE !== role) {
	throw new Error(`APP_ROLE must be "tenant" or "admin", got "${process.env.APP_ROLE}"`);
}

/** @type {import('mdsvex').MdsvexOptions} */
const mdsvexOptions = {
	extensions: ['.md'],
	layout: {
		markdown: resolve(__dirname, './src/lib/layouts/markdown.svelte')
	}
};

/** @type {import('@sveltejs/kit').Config} */
const config = {
	extensions: ['.svelte', '.md'],
	preprocess: [vitePreprocess(), mdsvex(mdsvexOptions)],
	kit: {
		...(role === 'admin' && {
			outDir: '.svelte-kit-admin',
			files: { routes: 'src/routes-admin', assets: 'static-admin' }
		}),
		adapter: adapter({
			pages: role === 'admin' ? 'build-admin' : 'build',
			assets: role === 'admin' ? 'build-admin' : 'build',
			fallback: '200.html',
			precompress: false,
			strict: true
		}),
		prerender: {
			handleHttpError: ({ path, referrer, message }) => {
				// Ignore missing favicon errors
				if (path === '/favicon.png') {
					return;
				}
				throw new Error(message);
			}
		}
	}
};

export default config;
