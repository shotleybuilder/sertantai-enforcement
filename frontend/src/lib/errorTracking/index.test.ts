import { describe, expect, it } from 'vitest';
import type { ErrorEvent } from '@sentry/svelte';
import {
	isSensitiveKey,
	redactText,
	scrubBreadcrumb,
	scrubEvent,
	scrubUrl,
	sentryEnvironment
} from './index';

const TOKEN = 'eyJhbGciOiJFZERTQSJ9.payload.sig';

describe('scrubUrl', () => {
	it('masks the sign-in token and keeps other params', () => {
		const url = scrubUrl(`https://app.sertantai.com/auth/callback?token=${TOKEN}&next=/browse#top`);
		expect(url).not.toContain(TOKEN);
		expect(url).toContain('next=%2Fbrowse');
		expect(url.endsWith('#top')).toBe(true);
	});

	it('leaves URLs without a query alone', () => {
		expect(scrubUrl('/browse')).toBe('/browse');
	});
});

describe('scrubEvent', () => {
	it('removes the token from the request, headers and breadcrumbs', () => {
		const event = {
			type: undefined,
			request: {
				url: `https://x.test/auth/callback?token=${TOKEN}`,
				query_string: `token=${TOKEN}`,
				headers: { Authorization: `Bearer ${TOKEN}`, 'User-Agent': 'ua' }
			},
			breadcrumbs: [
				{ category: 'navigation', data: { from: `/auth/callback?token=${TOKEN}`, to: '/' } }
			]
		} as ErrorEvent;

		const out = JSON.stringify(scrubEvent(event));
		expect(out).not.toContain(TOKEN);
		expect(out).toContain('User-Agent');
	});

	it('scrubs fetch breadcrumbs as they are recorded', () => {
		const crumb = scrubBreadcrumb({
			category: 'fetch',
			data: { url: `/api/x?jwt=${TOKEN}`, status_code: 500 }
		});
		expect(JSON.stringify(crumb)).not.toContain(TOKEN);
		expect(crumb.data?.status_code).toBe(500);
	});
});

// auth's credential params (hub#39)
const AUTH_KEYS = [
	'current_password',
	'new_password',
	'confirm',
	'session_token',
	'backup_code',
	'code_verifier',
	'state',
	'email',
	'passwd'
];
const JWT3 = 'eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl';

describe('the key rule', () => {
	it("masks auth's credential params in a URL and keeps the rest", () => {
		const query = AUTH_KEYS.map((k) => `${k}=v-${k}`).join('&');
		const url = scrubUrl(`/auth/github/callback?${query}&next=/browse`);
		expect(url).not.toContain('v-');
		expect(url).toContain('next=%2Fbrowse');
	});

	it('matches suffixes, exact names and case, not ordinary keys', () => {
		for (const k of ['Password', 'reset_token', 'EMAIL', 'code', 'jwt', 'secret'])
			expect(isSensitiveKey(k)).toBe(true);
		for (const k of ['next', 'sector', 'tokens_used', 'passwords_policy', 'codec'])
			expect(isSensitiveKey(k)).toBe(false);
	});
});

describe('text redaction', () => {
	it('replaces emails and JWTs and keeps the rest', () => {
		expect(redactText(`user a.b+c@example.co.uk failed: ${JWT3} expired`)).toBe(
			'user [email] failed: [jwt] expired'
		);
		expect(redactText('plain text')).toBe('plain text');
		expect(redactText(undefined)).toBeUndefined();
	});

	it('replaces a fleet API key, whole', () => {
		const key = `sk_sert_abcdefgh2345_${'0f'.repeat(32)}`;
		expect(redactText(`exchange failed for ${key}.`)).toBe('exchange failed for [api_key].');
		expect(redactText(`Bearer ${key}`)).toBe('Bearer [api_key]');
		expect(redactText('sk_sert is a prefix')).toBe('sk_sert is a prefix');
	});

	it('redacts the message, exception values and breadcrumbs of an event', () => {
		const event = {
			type: undefined,
			message: `failed for someone@example.com with sk_sert_abcdefgh2345_${'0f'.repeat(32)}`,
			exception: {
				values: [
					{
						type: 'Error',
						value: `bad token ${JWT3} for someone@example.com, key sk_sert_abcdefgh2345_${'0f'.repeat(32)}`
					}
				]
			},
			breadcrumbs: [
				{
					category: 'console',
					message: `saving someone@example.com sk_sert_abcdefgh2345_${'0f'.repeat(32)}`
				},
				{ category: 'navigation', data: { from: '/users/someone@example.com', to: '/' } }
			]
		} as ErrorEvent;

		const out = scrubEvent(event);
		const text = JSON.stringify(out);
		expect(text).not.toContain('someone@example.com');
		expect(text).not.toContain('eyJ');
		expect(text).not.toContain('sk_sert_');
		expect(out.exception?.values?.[0].type).toBe('Error');
	});
});

describe('the environment label', () => {
	it('labels a local hostname development, whatever the build says', () => {
		for (const host of ['localhost', '127.0.0.1', '::1', '[::1]', 'LOCALHOST']) {
			expect(sentryEnvironment(host, 'production')).toBe('development');
		}
	});

	it('uses the build setting elsewhere, or production', () => {
		expect(sentryEnvironment('sertantai.com', 'staging')).toBe('staging');
		expect(sentryEnvironment('sertantai.com', undefined)).toBe('production');
		expect(sentryEnvironment('sertantai.com', '')).toBe('production');
		expect(sentryEnvironment('localhost.example.com', undefined)).toBe('production');
	});
});
