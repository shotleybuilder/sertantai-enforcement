/** Cell formats for the grids: dates as `12 Mar 2025`, money as pounds. */

export function formatDate(value: unknown): string {
	if (typeof value !== 'string' || !value) return '—';
	const date = new Date(value);
	if (Number.isNaN(date.getTime())) return value;
	return date.toLocaleDateString('en-GB', { year: 'numeric', month: 'short', day: 'numeric' });
}

const pounds = new Intl.NumberFormat('en-GB', { style: 'currency', currency: 'GBP' });

export function formatMoney(value: unknown): string {
	if (value === null || value === undefined || value === '') return '—';
	const n = typeof value === 'number' ? value : Number(value);
	return Number.isFinite(n) ? pounds.format(n) : String(value);
}

/** Long text cut to `max` characters, for cells. */
export function truncate(max: number) {
	return (value: unknown): string => {
		if (typeof value !== 'string' || !value) return '—';
		return value.length > max ? `${value.slice(0, max)}…` : value;
	};
}
