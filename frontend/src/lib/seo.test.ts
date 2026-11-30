import { describe, expect, it } from 'vitest';
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PRERENDERED_PATHS, PUBLIC_PAGES, isPrerenderedPath } from './seo';

const root = resolve(__dirname, '../..');
const read = (p: string) => readFileSync(resolve(root, p), 'utf8');
const routeDir = (path: string) => `src/routes${path === '/' ? '' : path}`;

describe('prerendered public pages', () => {
	it('each has a +page.ts with prerender = true', () => {
		for (const path of PRERENDERED_PATHS) {
			const file = `${routeDir(path)}/+page.ts`;
			expect(existsSync(resolve(root, file)), file).toBe(true);
			expect(read(file)).toMatch(/export const prerender = true/);
		}
	});

	it('each has a title and a description long enough to categorise', () => {
		for (const [path, meta] of Object.entries(PUBLIC_PAGES)) {
			expect(meta.title, path).toMatch(/Sertantai/);
			expect(meta.description.length, path).toBeGreaterThan(40);
		}
	});

	it('the sitemap lists each one, and only those', () => {
		const locs = [
			...read('static/sitemap.xml').matchAll(
				/<loc>https:\/\/enforcement\.sertantai\.com(.*?)<\/loc>/g
			)
		].map((m) => m[1]);
		expect(locs).toEqual([...PRERENDERED_PATHS]);
	});

	it('the SPA fallback is 200.html, so index.html can be the prerendered home', () => {
		expect(read('svelte.config.js')).toMatch(/fallback: '200\.html'/);
	});

	it('isPrerenderedPath matches only those paths', () => {
		expect(isPrerenderedPath('/')).toBe(true);
		expect(isPrerenderedPath('/about')).toBe(true);
		expect(isPrerenderedPath('/cases')).toBe(false);
		expect(isPrerenderedPath('/about/')).toBe(false);
		expect(isPrerenderedPath('toString')).toBe(false);
	});
});

describe('static crawler files', () => {
	it('robots.txt points to the sitemap and keeps server and private areas out', () => {
		const robots = read('static/robots.txt');
		expect(robots).toMatch(/^Sitemap: https:\/\/enforcement\.sertantai\.com\/sitemap\.xml$/m);
		for (const p of ['/api/', '/electric/', '/live/', '/health', '/admin', '/auth/']) {
			expect(robots).toContain(`Disallow: ${p}`);
		}
	});

	it('the sitemap has no server endpoints', () => {
		expect(read('static/sitemap.xml')).not.toMatch(/\/(api|electric|live|health)\b/);
	});

	it('security.txt has a Contact and an Expires in the future (RFC 9116)', () => {
		const sec = read('static/.well-known/security.txt');
		expect(sec).toMatch(/^Contact: mailto:security@sertantai\.com$/m);
		const expires = sec.match(/^Expires: (.+)$/m)?.[1];
		expect(expires).toBeTruthy();
		expect(new Date(expires as string).getTime()).toBeGreaterThan(Date.now());
	});
});
