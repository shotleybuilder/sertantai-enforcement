import { describe, it, expect } from 'vitest';
import { escapeHtml } from './html';

describe('escapeHtml', () => {
	it('escapes markup and quotes', () => {
		expect(escapeHtml(`<img src=x onerror="alert('x')">&`)).toBe(
			'&lt;img src=x onerror=&quot;alert(&#39;x&#39;)&quot;&gt;&amp;'
		);
	});

	it('turns null and undefined into an empty string', () => {
		expect(escapeHtml(null)).toBe('');
		expect(escapeHtml(undefined)).toBe('');
	});
});
