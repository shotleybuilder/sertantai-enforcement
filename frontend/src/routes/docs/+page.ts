import { redirect } from '@sveltejs/kit';

// The old user help moved to /help (#60, the fleet help kit). Prerendered, so
// old links and bookmarks land on the new pages.
export const prerender = true;

export function load() {
	redirect(308, '/help');
}
