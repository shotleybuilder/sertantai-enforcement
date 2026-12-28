/**
 * The legislation page on GridLite (session 2026-12-28, gridlite for the
 * other tables, pass rule 3): each title links to `/legislation/<id>`.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen } from '@testing-library/svelte';
import { fakeGridServer, type FakeGridServer } from '$lib/grid/fake-server';

vi.mock('$app/env', () => ({ browser: true }));
vi.mock('$app/state', () => ({ page: { url: new URL('http://localhost/legislation') } }));

import LegislationPage from './+page.svelte';
import { clearKept } from '$lib/data/http';

let server: FakeGridServer;

beforeEach(() => {
	clearKept();
	localStorage.clear();
	server = fakeGridServer('legislation', {
		columns: [
			['id', 'text'],
			['legislation_title', 'text'],
			['legislation_year', 'number'],
			['total_offences', 'number']
		],
		rows: [
			{
				id: 'l-1',
				legislation_title: 'Health and Safety at Work etc. Act',
				legislation_year: 1974,
				total_offences: 400
			}
		]
	});
	vi.stubGlobal('fetch', server.fetch);
});

afterEach(() => vi.unstubAllGlobals());

describe('Legislation page', () => {
	it('asks for a page by offences, and links each title to its page', async () => {
		render(LegislationPage);

		const link = await screen.findByRole('link', { name: 'Health and Safety at Work etc. Act' });
		expect(link).toHaveAttribute('href', '/legislation/l-1');
		expect(server.last('flat').sorting).toEqual([{ column: 'total_offences', direction: 'desc' }]);
	});
});
