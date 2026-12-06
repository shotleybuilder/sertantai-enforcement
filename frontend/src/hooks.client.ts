import type { HandleClientError } from '@sveltejs/kit/hooks';
import { captureError, initErrorTracking } from '$lib/errorTracking';

// Error reports to GlitchTip (#25; the hub's devkit/errors). Off unless
// VITE_SENTRY_DSN is set at build time. Both apps (tenant and admin) share it.
initErrorTracking();

// Errors in load functions and navigation reach SvelteKit, not window.onerror.
export const handleError: HandleClientError = ({ error }) => {
	captureError(error);
};
