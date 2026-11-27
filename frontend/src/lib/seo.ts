/**
 * Public pages that are prerendered to static HTML, so a crawler without
 * JavaScript (search engines, web-filter categorisers) sees real content.
 *
 * Keep in sync with: each route's `+page.ts` (`prerender = true`) and
 * `static/sitemap.xml`. `seo.test.ts` checks both, and
 * `scripts/check-prerender.mjs` checks the build output.
 *
 * In prod, nginx serves these as `try_files $uri $uri.html $uri/ /200.html`
 * (sertantai-stack/nginx/conf.d/enforcement.sertantai.com.conf): the exact
 * .html wins, and unknown extensionless paths fall back to the SPA (200.html).
 */
export const SITE_URL = 'https://enforcement.sertantai.com';
export const SITE_NAME = 'Sertantai Enforcement';

export type PublicPage = { title: string; description: string };

export const PUBLIC_PAGES = {
	'/': {
		title: 'Sertantai Enforcement: UK environmental, health and safety enforcement data',
		description:
			'Search UK enforcement cases and notices from HSE, the Environment Agency, SEPA and Natural Resources Wales in plain English.'
	},
	'/about': {
		title: `About | ${SITE_NAME}`,
		description:
			'Sertantai Enforcement collects and publishes UK environmental, health and safety enforcement data from public regulator records.'
	},
	'/contact': {
		title: `Contact | ${SITE_NAME}`,
		description: 'Get in touch with Sertantai Enforcement for support, feedback or enquiries.'
	},
	'/docs': {
		title: `Documentation | ${SITE_NAME}`,
		description: 'How to search, filter and use UK enforcement data on Sertantai Enforcement.'
	},
	'/privacy': {
		title: `Privacy Policy | ${SITE_NAME}`,
		description: 'How Sertantai Enforcement collects, uses and protects your information.'
	},
	'/terms': {
		title: `Terms of Service | ${SITE_NAME}`,
		description: 'The terms that govern your use of Sertantai Enforcement.'
	},
	'/support': {
		title: `Support | ${SITE_NAME}`,
		description: 'Help using Sertantai Enforcement: FAQs and troubleshooting.'
	}
} as const satisfies Record<string, PublicPage>;

export type PublicPath = keyof typeof PUBLIC_PAGES;

export const PRERENDERED_PATHS = Object.keys(PUBLIC_PAGES) as PublicPath[];

export function isPrerenderedPath(pathname: string): pathname is PublicPath {
	return Object.hasOwn(PUBLIC_PAGES, pathname);
}
