/**
 * Where to send the user after `/auth/callback` (split step 7, #15; SIF's rule).
 *
 * `dest` comes from the URL, so it is only honoured as a same-site path:
 * anything absolute or protocol-relative (`https://…`, `//host`, `/\host`)
 * falls back, to avoid an open redirect.
 */
export const DEFAULT_DEST = '/cases';

export function safeDest(dest: string | null | undefined): string {
	if (!dest || !dest.startsWith('/') || dest.startsWith('//') || dest.startsWith('/\\')) {
		return DEFAULT_DEST;
	}
	return dest;
}
