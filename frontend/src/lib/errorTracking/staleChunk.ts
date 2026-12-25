/**
 * The fleet errors kit's master (devkit/errors/staleChunk.ts in the hub; hub#62,
 * from SIF 945983b). Every app keeps an identical copy at
 * frontend/src/lib/errorTracking/staleChunk.ts: change the master, never a copy.
 *
 * A tab opened before a deploy asks for code chunks the new build no longer
 * has, so its next navigation fails with "error loading dynamically imported
 * module" (Firefox) or "Failed to fetch dynamically imported module"
 * (Chromium), "Importing a module script failed" (Safari). The cure is to load
 * the page fresh: once, so a chunk that is truly missing still reaches error
 * tracking instead of looping.
 *
 * In hooks.client.ts:
 *   if (isStaleChunk(error) && reloadOnce(event.url.href)) return;
 *   captureError(error);
 */

const STALE =
	/(error loading|failed to fetch) dynamically imported module|importing a module script failed/i;

const KEY = 'sertantai:stale-chunk-reload';
const WINDOW_MS = 10_000;

export function isStaleChunk(error: unknown): boolean {
	const message = error instanceof Error ? error.message : String(error ?? '');
	return STALE.test(message);
}

/**
 * Send the browser to `href` with a full load, unless this tab already did so
 * in the last 10 s. True when it navigated (the caller then reports nothing).
 */
export function reloadOnce(
	href: string,
	go: (href: string) => void = (h) => window.location.assign(h),
	storage: Pick<Storage, 'getItem' | 'setItem'> | null = safeSession(),
	now: number = Date.now()
): boolean {
	try {
		const last = storage?.getItem(KEY);
		if (last != null && now - Number(last) < WINDOW_MS) return false;
		storage?.setItem(KEY, String(now));
	} catch {
		// No session storage: still reload; the browser's own cache breaks a loop.
	}
	go(href);
	return true;
}

function safeSession(): Storage | null {
	try {
		return window.sessionStorage;
	} catch {
		return null;
	}
}
