#!/usr/bin/env node
// Post-build check: every public page is a real, crawlable .html file, and the
// SPA fallback is 200.html (not index.html). Run after `vite build`.
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const build = resolve(import.meta.dirname, '../build');
const seo = readFileSync(resolve(import.meta.dirname, '../src/lib/seo.ts'), 'utf8');
const block = seo.slice(seo.indexOf('PUBLIC_PAGES = {'), seo.indexOf('} as const'));
const paths = [...block.matchAll(/^\t'(\/[^']*)': \{/gm)].map((m) => m[1]);

const failures = [];
const fileFor = (p) => (p === '/' ? 'index.html' : `${p.slice(1)}.html`);
const text = (html) =>
	html
		.replace(/<script[\s\S]*?<\/script>/g, '')
		.replace(/<style[\s\S]*?<\/style>/g, '')
		.replace(/<head>[\s\S]*?<\/head>/, '')
		.replace(/<[^>]+>/g, ' ')
		.replace(/\s+/g, ' ')
		.trim();

if (paths.length === 0) failures.push('no public paths parsed from src/lib/seo.ts');

for (const p of paths) {
	const file = resolve(build, fileFor(p));
	if (!existsSync(file)) {
		failures.push(`${p}: missing ${fileFor(p)}`);
		continue;
	}
	const html = readFileSync(file, 'utf8');
	if (!/<title>[^<]+<\/title>/.test(html)) failures.push(`${p}: no <title>`);
	if (!/<meta name="description" content="[^"]+"/.test(html))
		failures.push(`${p}: no meta description`);
	const len = text(html).length;
	if (len <= 300) failures.push(`${p}: only ${len} chars of visible text`);
}

const fallback = resolve(build, '200.html');
if (!existsSync(fallback)) failures.push('missing 200.html (SPA fallback)');
else if (/<title>/.test(readFileSync(fallback, 'utf8')))
	failures.push('200.html should be the bare SPA shell');

for (const f of ['robots.txt', 'sitemap.xml', '.well-known/security.txt']) {
	if (!existsSync(resolve(build, f))) failures.push(`missing ${f}`);
}

if (failures.length) {
	console.error('✗ prerender check failed:\n  ' + failures.join('\n  '));
	process.exit(1);
}
console.log(`✓ prerender check: ${paths.length} public pages, 200.html fallback, crawler files`);
