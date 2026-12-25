import type { HandleClientError } from '@sveltejs/kit/hooks';
import { captureError, initErrorTracking } from '$lib/errorTracking';
import { isStaleChunk, reloadOnce } from '$lib/errorTracking/staleChunk';

// Error reports to GlitchTip (#25; the hub's devkit/errors). Off unless
// VITE_SENTRY_DSN is set at build time. Both apps (tenant and admin) share it.
initErrorTracking();

// Errors in load functions and navigation reach SvelteKit, not window.onerror.
// A tab left open over a deploy asks for chunks the new build no longer has:
// load the target page fresh, once, instead of reporting it (#66, hub#62).
export const handleError: HandleClientError = ({ error, event }) => {
	if (isStaleChunk(error) && reloadOnce(event.url.href)) return;
	captureError(error);
};
