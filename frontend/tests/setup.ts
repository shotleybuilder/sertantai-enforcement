import { afterEach, vi } from 'vitest';
import { cleanup } from '@testing-library/svelte';
import '@testing-library/jest-dom';

// Cleanup after each test
afterEach(() => {
	cleanup();
});

// Mock SvelteKit modules
const appEnv = {
	browser: true, // Set to true for client-side rendering in tests
	dev: true,
	building: false,
	version: 'test'
};
vi.mock('$app/env', () => appEnv);
// Kit 3's deprecated name, still imported by @shotleybuilder/svelte-table-kit
vi.mock('$app/environment', () => appEnv);

vi.mock('$app/navigation', () => ({
	goto: vi.fn(),
	invalidate: vi.fn(),
	invalidateAll: vi.fn(),
	preloadData: vi.fn(),
	preloadCode: vi.fn(),
	beforeNavigate: vi.fn(),
	afterNavigate: vi.fn()
}));

vi.mock('$app/state', () => ({
	page: { url: new URL('http://localhost'), params: {} },
	navigating: { current: null },
	updated: { current: false }
}));
