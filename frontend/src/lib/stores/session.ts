/**
 * The signed-in session's claims (split step 7, #15). `null` means signed out
 * or not loaded yet. Loaded by `loadSession` in `$lib/stores/auth`; reset by
 * `endSession` in `$lib/auth/client` (kept apart so neither imports the other).
 */
import { writable } from 'svelte/store';

export interface Session {
	sub: string;
	org_id: string;
	role: 'owner' | 'admin' | 'member' | 'viewer';
	name: string | null;
	email: string | null;
	org_name: string | null;
}

export const session = writable<Session | null>(null);
