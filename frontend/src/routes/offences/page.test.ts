/**
 * The offences page on GridLite (session 2026-12-28, gridlite for the other
 * tables, pass rule 3): the server's parent, reference and severity, with
 * severity as a coloured badge.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/svelte';
import { fakeGridServer, type FakeGridServer } from '$lib/grid/fake-server';

vi.mock('$app/env', () => ({ browser: true }));
vi.mock('$app/state', () => ({ page: { url: new URL('http://localhost/offences') } }));

import OffencesPage from './+page.svelte';
import { clearKept } from '$lib/data/http';

let server: FakeGridServer;

beforeEach(() => {
	clearKept();
	localStorage.clear();
	server = fakeGridServer('offences', {
		columns: [
			['id', 'text'],
			['offence_description', 'text'],
			['parent_type', 'text'],
			['parent_reference', 'text'],
			['fine', 'number'],
			['severity_category', 'text']
		],
		rows: [
			{
				id: 'f-1',
				offence_description: 'Failed to ensure safety',
				parent_type: 'Case',
				parent_reference: 'REF-1',
				fine: 20000,
				severity_category: 'High'
			},
			{
				id: 'f-2',
				offence_description: 'Minor breach',
				parent_type: 'Notice',
				parent_reference: null,
				fine: 0,
				severity_category: 'None'
			}
		]
	});
	vi.stubGlobal('fetch', server.fetch);
});

afterEach(() => vi.unstubAllGlobals());

describe('Offences page', () => {
	it('asks for a page of offences by fine, with parent and severity', async () => {
		render(OffencesPage);

		await waitFor(() => expect(screen.getByText('Failed to ensure safety')).toBeInTheDocument());
		expect(server.last('flat').sorting).toEqual([{ column: 'fine', direction: 'desc' }]);
		expect(screen.getByText('REF-1')).toBeInTheDocument();
		expect(screen.getByText('Case')).toBeInTheDocument();

		const badges = screen.getAllByTestId('badge');
		expect(badges).toHaveLength(1);
		expect(badges[0]).toHaveTextContent('High');
		expect(badges[0]).toHaveClass('bg-danger-soft');
	});
});
