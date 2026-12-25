// Sertantai design kit: the fleet's apps, for the header's app switcher.
// The kit holds no origins: each app passes its own from its env, so dev and
// prod differ by env alone. Master: sertantai-hub devkit/design/apps.ts.
import type { AppLink } from './SertantaiHeader.svelte';

export type FleetApp = {
	/** The app's key: its data-app value, and its key in the token's `apps` claim. */
	key: string;
	label: string;
	/** Shown only to users whose token's `apps` claim grants it. */
	gated: boolean;
};

/** In switcher order; the hub first. `gated` follows the hub's dashboard tiles. */
export const FLEET_APPS: readonly FleetApp[] = [
	{ key: 'hub', label: 'Hub', gated: false },
	{ key: 'control', label: 'Control', gated: true },
	{ key: 'sif', label: 'SIF', gated: true },
	// The SIF demo (sif-demo.sertantai.com, synthetic data; hub#61): its users hold
	// `sif_demo`, never `sif`. Listed only where an app passes its origin.
	{ key: 'sif_demo', label: 'SIF demo', gated: true },
	{ key: 'calibration', label: 'Calibration', gated: true },
	{ key: 'enforcement', label: 'Enforcement', gated: false },
	{ key: 'compliance', label: 'Compliance', gated: false }
];

export type SwitcherOptions = {
	/** This app's key; it is left out of its own switcher. */
	current: string;
	/** Each app's origin from this app's env ('' for a same-origin hub). No entry: left out. */
	urls: Partial<Record<string, string>>;
	/** The token's `apps` claim, e.g. {"sif": "member"}. */
	granted?: Record<string, unknown> | null;
	/** Apps not deployed here (e.g. the hub's COMING_SOON_SERVICES). */
	comingSoon?: Iterable<string>;
};

/** The header's `apps` prop: the hub links to its dashboard, every other app
 * through its /auth/callback, as the hub's tiles do. */
export function appSwitcher({
	current,
	urls,
	granted = null,
	comingSoon = []
}: SwitcherOptions): AppLink[] {
	const soon = new Set(comingSoon);
	return FLEET_APPS.filter((app) => {
		if (app.key === current || soon.has(app.key)) return false;
		if (urls[app.key] === undefined) return false;
		return !app.gated || Boolean(granted?.[app.key]);
	}).map((app) => {
		const origin = (urls[app.key] as string).replace(/\/+$/, '');
		const href = app.key === 'hub' ? `${origin}/dashboard` : `${origin}/auth/callback?dest=%2F`;
		return { key: app.key, label: app.label, href };
	});
}
