import { redirect } from '@sveltejs/kit';

// The admin pages live under /admin, as before the split
export function load() {
	redirect(307, '/admin');
}
