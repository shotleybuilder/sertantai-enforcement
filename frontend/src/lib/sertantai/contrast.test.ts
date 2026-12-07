// Master: sertantai-hub devkit/design/contrast.test.ts (runs from each app's copy).
// WCAG AA contrast for every token pair the kit promises, in light and dark, for
// the brand and every app's accent. Values are read from sertantai.css itself.
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';

// Read from disk: a ?raw import of a .css file goes through Tailwind's transform.
const css = readFileSync(`${import.meta.dirname}/sertantai.css`, 'utf8');

type Tokens = Record<string, string>;

function luminance(hex: string): number {
	const h = hex.replace('#', '');
	const [r, g, b] = [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16) / 255);
	const f = (c: number) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
	return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
}

export function ratio(a: string, b: string): number {
	const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
	return (hi + 0.05) / (lo + 0.05);
}

// Every innermost `selector { --sx-*: #hex; … }` block, by its selector text.
function blocks(): Map<string, Tokens> {
	const out = new Map<string, Tokens>();
	const bare = css.replace(/\/\*[\s\S]*?\*\//g, '');
	for (const m of bare.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
		const tokens: Tokens = {};
		for (const d of m[2].matchAll(/--sx-([a-z-]+):\s*(#[0-9a-f]{6})\s*;/gi)) tokens[d[1]] = d[2];
		if (Object.keys(tokens).length)
			out.set(m[1].trim().replace(/\s+/g, ' ').replace(/"/g, "'"), tokens);
	}
	return out;
}

const all = blocks();
const get = (sel: string): Tokens => {
	const t = all.get(sel);
	if (!t) throw new Error(`sertantai.css has no block ${sel}`);
	return t;
};
const light = get(':root');
const darkMedia = get(":root:not([data-theme='light'])");
const darkChoice = get(":root[data-theme='dark']");
const apps = [...all.keys()]
	.map((s) => s.match(/^:root\[data-app='([a-z-]+)'\]$/)?.[1])
	.filter((a): a is string => !!a);

const SOLIDS = ['brand', 'accent', 'ok', 'warn', 'danger', 'info'];

function pairs(t: Tokens): [string, string, number][] {
	const p: [string, string, number][] = [];
	for (const fg of ['ink', 'ink-soft', 'muted'])
		for (const bg of ['surface', 'raised', 'sunken']) p.push([fg, bg, 4.5]);
	p.push(['faint', 'raised', 3]);
	for (const fg of ['brand', 'accent'])
		for (const bg of ['surface', 'raised']) p.push([fg, bg, 4.5]);
	for (const s of SOLIDS) {
		p.push(
			['on-solid', s, 4.5],
			['on-solid', `${s}-strong`, 4.5],
			[`${s}-strong`, `${s}-soft`, 4.5]
		);
	}
	for (const fg of ['focus', 'line-strong'])
		for (const bg of ['surface', 'raised']) p.push([fg, bg, 3]);
	for (const [fg, bg] of p) {
		if (!t[fg] || !t[bg]) throw new Error(`missing token ${t[fg] ? bg : fg}`);
	}
	return p;
}

function failures(t: Tokens): string[] {
	return pairs(t)
		.map(([fg, bg, min]) => [fg, bg, min, ratio(t[fg], t[bg])] as const)
		.filter(([, , min, r]) => r < min)
		.map(([fg, bg, min, r]) => `${fg} on ${bg}: ${r.toFixed(2)} < ${min}`);
}

describe('contrast helper', () => {
	it('matches WCAG at the 4.5 boundary', () => {
		expect(ratio('#767676', '#ffffff')).toBeGreaterThanOrEqual(4.5);
		expect(ratio('#777777', '#ffffff')).toBeLessThan(4.5);
	});

	it('finds a failing pair', () => {
		const bad = { ...light, muted: '#9a9a9a' };
		expect(failures(bad).some((f) => f.startsWith('muted on'))).toBe(true);
	});
});

describe('sertantai.css', () => {
	it('defines the same dark values for the OS setting and the user choice', () => {
		expect(darkChoice).toEqual(darkMedia);
	});

	it('has an accent block for each app, light and dark', () => {
		expect(apps.sort()).toEqual(['assessment', 'calibration', 'compliance', 'enforcement', 'sif']);
		for (const app of apps) {
			expect(get(`:root[data-app='${app}'][data-theme='dark']`)).toEqual(
				get(`:root[data-app='${app}']:not([data-theme='light'])`)
			);
		}
	});

	it('passes AA in light, with the brand as accent (the hub)', () => {
		expect(failures(light)).toEqual([]);
	});

	it('passes AA in dark, with the brand as accent (the hub)', () => {
		expect(failures({ ...light, ...darkChoice })).toEqual([]);
	});

	it.each(['assessment', 'calibration', 'compliance', 'enforcement', 'sif'])(
		'passes AA for the %s accent in light and dark',
		(app) => {
			expect(failures({ ...light, ...get(`:root[data-app='${app}']`) })).toEqual([]);
			expect(
				failures({ ...light, ...darkChoice, ...get(`:root[data-app='${app}'][data-theme='dark']`) })
			).toEqual([]);
		}
	);
});
