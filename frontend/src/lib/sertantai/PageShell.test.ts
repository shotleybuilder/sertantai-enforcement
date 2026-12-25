// Master: sertantai-hub devkit/design/PageShell.test.ts (runs from each app's copy).
import { describe, it, expect } from 'vitest';
import { render } from '@testing-library/svelte';
import { createRawSnippet } from 'svelte';
import PageShell from './PageShell.svelte';

const children = createRawSnippet(() => ({ render: () => '<p>Body</p>' }));

describe('PageShell', () => {
	it.each([
		['narrow', 'max-w-3xl'],
		['default', 'max-w-page'],
		['full', null]
	] as const)('%s width', (width, cls) => {
		const { container } = render(PageShell, { width, children });
		const mains = container.querySelectorAll('main');
		expect(mains).toHaveLength(1);
		const main = mains[0];
		expect(main.dataset.width).toBe(width);
		expect(main.textContent).toContain('Body');
		const maxW = [...main.classList].filter((c) => c.startsWith('max-w-'));
		expect(maxW).toEqual(cls ? [cls] : []);
	});

	it('pads by default, and not when flush', () => {
		const padded = render(PageShell, { children }).container.querySelector('main');
		expect(padded?.classList.contains('px-4')).toBe(true);
		const flush = render(PageShell, {
			width: 'full',
			flush: true,
			children
		}).container.querySelectorAll('main')[0];
		expect(flush.classList.contains('px-4')).toBe(false);
		expect(flush.classList.contains('py-8')).toBe(false);
	});

	it('defaults to the header width', () => {
		const { container } = render(PageShell, { children });
		expect(container.querySelector('main')?.classList.contains('max-w-page')).toBe(true);
	});
});
