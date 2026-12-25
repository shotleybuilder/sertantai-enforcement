/**
 * Error tracking: browser errors go to GlitchTip (Sentry-compatible).
 *
 * Off unless VITE_SENTRY_DSN is set at build time (.env.production). Reports
 * carry the release version and no credentials: the sign-in token arrives in
 * the /auth/callback URL, so token-like query params are masked everywhere a
 * URL can appear, and email- and JWT-shaped text is redacted from messages,
 * exception values and breadcrumbs. No IP, cookies, headers or bodies are
 * collected. The key rule matches the backend's (Sertantai.ErrorTracking).
 * Reports from a local hostname (the dev container) are labelled `development`.
 */
import * as Sentry from '@sentry/svelte';
import type { Breadcrumb, ErrorEvent } from '@sentry/svelte';

// Masked by exact (lower-cased) name; any key ending in password or token is too.
const SENSITIVE_KEYS = [
	'passwd',
	'jwt',
	'code',
	'secret',
	'confirm',
	'backup_code',
	'code_verifier',
	'state',
	'email'
];
const SENSITIVE_SUFFIXES = ['password', 'token'];
// Sentry's own deny list takes exact names, so it gets the common suffixed ones too.
const DENY_PARAMS = [
	...SENSITIVE_KEYS,
	'password',
	'current_password',
	'new_password',
	'token',
	'access_token',
	'refresh_token',
	'id_token',
	'session_token'
];
const MASK = '*********';
const EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g;
const JWT = /eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]*)?/g;
// A fleet API key (hub docs/api-keys.md §2): sk_sert_<id>_<secret>.
const API_KEY = /sk_sert_[A-Za-z0-9_]+/g;

/** Whether a param name holds a credential or an email. */
export function isSensitiveKey(key: string): boolean {
	const k = key.toLowerCase();
	return SENSITIVE_KEYS.includes(k) || SENSITIVE_SUFFIXES.some((s) => k.endsWith(s));
}

/** Replace API-key-, JWT- and email-shaped substrings with [api_key], [jwt] and [email]. */
export function redactText<T>(text: T): T {
	if (typeof text !== 'string') return text;
	return text.replace(API_KEY, '[api_key]').replace(JWT, '[jwt]').replace(EMAIL, '[email]') as T;
}

/** Mask sensitive query params in a URL (absolute or relative). */
export function scrubUrl(url: string): string {
	const match = url.match(/^([^?#]*)\?([^#]*)(#.*)?$/);
	if (!match) return url;
	const [, base, query, hash = ''] = match;
	const params = new URLSearchParams(query);
	for (const key of [...params.keys()]) {
		if (isSensitiveKey(key)) params.set(key, MASK);
	}
	return `${base}?${params.toString()}${hash}`;
}

function scrubData(data: Record<string, unknown> | undefined) {
	if (!data) return data;
	const out: Record<string, unknown> = { ...data };
	for (const key of ['url', 'from', 'to']) {
		if (typeof out[key] === 'string') out[key] = redactText(scrubUrl(out[key] as string));
	}
	return out;
}

export function scrubEvent(event: ErrorEvent): ErrorEvent {
	if (event.request?.url) event.request.url = scrubUrl(event.request.url);
	if (event.request?.query_string) delete event.request.query_string;
	if (event.request?.headers) {
		// The Authorization header must never leave the browser in a report.
		for (const key of Object.keys(event.request.headers)) {
			if (key.toLowerCase() === 'authorization') delete event.request.headers[key];
		}
	}
	if (event.user) delete event.user.ip_address;
	if (event.message) event.message = redactText(event.message);
	for (const ex of event.exception?.values ?? []) ex.value = redactText(ex.value);
	event.breadcrumbs = event.breadcrumbs?.map(scrubBreadcrumb);
	return event;
}

export function scrubBreadcrumb(crumb: Breadcrumb): Breadcrumb {
	return { ...crumb, message: redactText(crumb.message), data: scrubData(crumb.data) };
}

const LOCAL_HOSTS = ['localhost', '127.0.0.1', '::1', '[::1]'];

/**
 * The environment a report is labelled with. The DSN and VITE_SENTRY_ENVIRONMENT
 * are build-time, so the dev container runs the prod build; a local hostname
 * marks it `development` instead.
 */
export function sentryEnvironment(hostname: string, configured?: string): string {
	if (LOCAL_HOSTS.includes(hostname.toLowerCase())) return 'development';
	return configured || 'production';
}

export function initErrorTracking(): void {
	const dsn = import.meta.env.VITE_SENTRY_DSN;
	if (!dsn) return;

	Sentry.init({
		dsn,
		release: __APP_VERSION__,
		environment: sentryEnvironment(
			window.location.hostname,
			import.meta.env.VITE_SENTRY_ENVIRONMENT
		),
		// Collect nothing personal: no user info or IP, cookies, headers or
		// bodies. Query params are kept for debugging, minus credentials.
		dataCollection: {
			userInfo: false,
			cookies: false,
			httpHeaders: false,
			httpBodies: [],
			urlQueryParams: { deny: DENY_PARAMS }
		},
		beforeSend: scrubEvent,
		beforeBreadcrumb: scrubBreadcrumb
	});
}

export function captureError(error: unknown): void {
	Sentry.captureException(error);
}
