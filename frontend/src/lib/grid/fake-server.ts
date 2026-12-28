/**
 * A fake enforcement API for page tests of the grids: `/api/agencies`,
 * `/api/session`, and one grid's `GET /api/grid/<name>/<kind>` answering as
 * the kit's HTTP protocol does, from fixed rows (it doesn't filter: tests
 * check the descriptors the page sends, `requests` and `last`).
 */

type DataType = 'text' | 'number' | 'date' | 'boolean';

export interface FakeGridServer {
	fetch: (input: RequestInfo | URL, init?: RequestInit) => Promise<Response>;
	/** The decoded descriptors sent for `kind`, oldest first. */
	requests: (kind: string) => Record<string, unknown>[];
	/** The newest descriptor sent for `kind`; throws if there is none. */
	last: (kind: string) => Record<string, unknown>;
}

const AGENCIES = [
	{ id: 'agency-hse', code: 'hse', name: 'Health and Safety Executive' },
	{ id: 'agency-ea', code: 'ea', name: 'Environment Agency' }
];

const ok = (body: unknown) =>
	new Response(JSON.stringify(body), {
		status: 200,
		headers: { 'content-type': 'application/json' }
	});

function decode(d: string | null): Record<string, unknown> {
	if (!d) return {};
	const b64 = d.replace(/-/g, '+').replace(/_/g, '/');
	const json = new TextDecoder().decode(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)));
	return JSON.parse(json);
}

export function fakeGridServer(
	grid: string,
	{
		columns,
		rows,
		totals = () => ({ count: rows.length, sums: {} })
	}: {
		columns: [string, DataType][];
		rows: Record<string, unknown>[];
		/** The `totals` answer for a descriptor; may be async, to test late answers. */
		totals?: (d: Record<string, unknown>) => unknown | Promise<unknown>;
	}
): FakeGridServer {
	const sent: { kind: string; d: Record<string, unknown> }[] = [];
	const fields = columns.map(([name, dataType]) => ({ name, dataType }));

	async function fetch(input: RequestInfo | URL): Promise<Response> {
		const url = new URL(typeof input === 'string' ? input : input.toString(), 'http://localhost');

		if (url.pathname === '/api/agencies') return ok({ data: AGENCIES });
		if (url.pathname === '/api/session') return new Response('', { status: 401 });

		const prefix = `/api/grid/${grid}/`;
		if (!url.pathname.startsWith(prefix)) return new Response('', { status: 404 });

		const kind = url.pathname.slice(prefix.length);
		const d = decode(url.searchParams.get('d'));
		sent.push({ kind, d });

		switch (kind) {
			case 'introspect':
				return ok({
					columns: columns.map(([name, dataType]) => ({
						name,
						dataType,
						postgresType: dataType,
						nullable: true,
						hasDefault: false
					})),
					allowedColumns: columns.map(([name]) => name),
					maxPageSize: 500
				});
			case 'flat':
			case 'groupDetail':
				return ok({ rows, fields });
			case 'count':
			case 'groupCount':
				return ok({ count: rows.length });
			case 'distinct':
				return ok({ values: [] });
			case 'range':
				return ok(null);
			case 'totals':
				return ok(await totals(d));
			case 'groupSummary':
				return ok({ rows: [], fields: [] });
			default:
				return new Response('', { status: 404 });
		}
	}

	const requests = (kind: string) => sent.filter((s) => s.kind === kind).map((s) => s.d);

	return {
		fetch,
		requests,
		last(kind) {
			const all = requests(kind);
			if (all.length === 0) throw new Error(`no ${kind} request`);
			return all[all.length - 1];
		}
	};
}
