// Master: sertantai-hub devkit/design/NoAccess.test.ts (runs from each app's copy).
import { describe, it, expect } from 'vitest';
import { render, screen } from '@testing-library/svelte';
import NoAccess from './NoAccess.svelte';

describe('NoAccess', () => {
	it('shows the message and a default link back to the hub', () => {
		render(NoAccess, { message: 'Ask your admin for access.', backHref: 'https://sertantai.com' });
		expect(screen.getByRole('heading', { name: 'No access' })).toBeTruthy();
		expect(screen.getByText('Ask your admin for access.')).toBeTruthy();
		const link = screen.getByRole('link', { name: 'Back to the hub' });
		expect(link.getAttribute('href')).toBe('https://sertantai.com');
	});

	it('takes a title and a link label', () => {
		render(NoAccess, {
			title: 'Not enabled',
			message: 'SIF is not enabled for your organisation.',
			backHref: '/',
			backLabel: 'Home'
		});
		expect(screen.getByRole('heading', { name: 'Not enabled' })).toBeTruthy();
		expect(screen.getByRole('link', { name: 'Home' })).toBeTruthy();
	});
});
