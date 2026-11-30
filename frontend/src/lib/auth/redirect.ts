/**
 * Where to send the user after `/auth/callback` (split step 7, #15).
 *
 * `dest` comes from the URL, so it is only honoured as a same-origin path. It
 * is resolved the way the browser would resolve it, and kept only if it stays
 * on this origin: a prefix check alone lets `/\t/evil.example` through, since
 * the URL parser strips tabs (code review 2026-11-30, finding 2).
 */
export const DEFAULT_DEST = '/cases';

export function safeDest(dest: string | null | undefined, origin?: string): string {
	if (!dest || !dest.startsWith('/')) return DEFAULT_DEST;

	const base = origin ?? window.location.origin;
	try {
		const url = new URL(dest, base);
		if (url.origin !== new URL(base).origin) return DEFAULT_DEST;
		return `${url.pathname}${url.search}${url.hash}`;
	} catch {
		return DEFAULT_DEST;
	}
}
