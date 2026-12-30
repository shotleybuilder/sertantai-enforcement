// Enforcement's help pages keep the help kit's contract (hub devkit/help/README.md §3, §6):
// every page has its frontmatter and the help layout, and the index links every
// page and no missing one.
import { describe, it, expect } from 'vitest';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const DIR = join(process.cwd(), 'src/routes/help');

function frontmatter(path: string): Record<string, string> {
	const text = readFileSync(path, 'utf8');
	const m = text.match(/^---\n([\s\S]*?)\n---\n/);
	if (!m) return {};
	return Object.fromEntries(
		m[1]
			.split('\n')
			.map((line) => line.match(/^([a-z]+):\s*(.*)$/))
			.filter((x): x is RegExpMatchArray => x !== null)
			.map((x) => [x[1], x[2].trim()])
	);
}

const slugs = readdirSync(DIR).filter((d) => statSync(join(DIR, d)).isDirectory());
const pages = [
	{ route: '/help', file: join(DIR, '+page.md') },
	...slugs.map((s) => ({ route: `/help/${s}`, file: join(DIR, s, '+page.md') }))
];

describe('help pages', () => {
	it('has an index and at least one page', () => {
		expect(slugs.length).toBeGreaterThan(0);
	});

	it.each(pages)('$route has the help layout and complete frontmatter', ({ route, file }) => {
		const fm = frontmatter(file);
		expect(fm.layout, route).toBe('help');
		expect(fm.title, route).toBeTruthy();
		expect(fm.description, route).toBeTruthy();
		expect(fm.verified, route).toMatch(/^\d{4}-\d{2}-\d{2}$/);
		expect(fm.covers, route).toMatch(/^\[.+\]$/);
	});

	it('the index links every page, and only pages that exist', () => {
		const index = readFileSync(join(DIR, '+page.md'), 'utf8');
		const linked = [...index.matchAll(/\]\(\/help\/([a-z0-9-]+)\)/g)].map((m) => m[1]);
		expect([...new Set(linked)].sort()).toEqual([...slugs].sort());
		expect(frontmatter(join(DIR, '+page.md')).index).toBe('true');
	});
});
