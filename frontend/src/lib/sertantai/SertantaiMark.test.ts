// Master: sertantai-hub devkit/design/SertantaiMark.test.ts (runs from each app's copy).
import { describe, it, expect } from 'vitest';
import { render, screen } from '@testing-library/svelte';
import SertantaiMark from './SertantaiMark.svelte';

describe('SertantaiMark', () => {
	it('is an image named Sertantai', () => {
		render(SertantaiMark);
		const svg = screen.getByRole('img', { name: 'Sertantai' });
		expect(svg.tagName.toLowerCase()).toBe('svg');
	});

	it('takes a size', () => {
		render(SertantaiMark, { size: 40 });
		expect(screen.getByRole('img').getAttribute('width')).toBe('40');
	});

	it('is hidden from assistive tech with an empty title', () => {
		const { container } = render(SertantaiMark, { title: '' });
		expect(screen.queryByRole('img')).toBeNull();
		expect(container.querySelector('svg')?.getAttribute('aria-hidden')).toBe('true');
	});
});
