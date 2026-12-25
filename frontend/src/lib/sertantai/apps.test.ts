// Master: sertantai-hub devkit/design/apps.test.ts (runs from each app's copy).
import { describe, it, expect } from 'vitest';
import { appSwitcher, FLEET_APPS } from './apps';

const urls = {
	hub: 'https://sertantai.com',
	control: 'https://control.sertantai.com',
	sif: 'https://sif.sertantai.com/',
	calibration: 'https://calibration.sertantai.com',
	enforcement: 'https://enforcement.sertantai.com',
	compliance: 'https://compliance.sertantai.com'
};
const keys = (links: { key: string }[]) => links.map((l) => l.key);

describe('appSwitcher', () => {
	it('lists the hub first, and the apps in a fixed order', () => {
		expect(FLEET_APPS[0].key).toBe('hub');
	});

	it('in the hub: the ungated apps, plus the granted ones', () => {
		const hubUrls = { ...urls, hub: '' };
		expect(
			keys(appSwitcher({ current: 'hub', urls: hubUrls, granted: { sif: 'member', control: 'member' } }))
		).toEqual(['control', 'sif', 'enforcement', 'compliance']);
		expect(keys(appSwitcher({ current: 'hub', urls: hubUrls, granted: {} }))).toEqual([
			'enforcement',
			'compliance'
		]);
	});

	it('leaves out a gated app without the grant, a coming-soon app and an app with no URL', () => {
		const noCal: Partial<typeof urls> = { ...urls };
		delete noCal.calibration;
		const links = appSwitcher({
			current: 'hub',
			urls: noCal,
			granted: { calibration: 'member', control: 'member' },
			comingSoon: new Set(['compliance'])
		});
		expect(keys(links)).toEqual(['control', 'enforcement']);
	});

	it('in an app: the hub first, to its dashboard; others through their callback', () => {
		const links = appSwitcher({ current: 'sif', urls, granted: { sif: 'member', control: 'member' } });
		expect(links[0]).toEqual({ key: 'hub', label: 'Hub', href: 'https://sertantai.com/dashboard' });
		expect(keys(links)).not.toContain('sif');
		expect(links.find((l) => l.key === 'control')?.href).toBe(
			'https://control.sertantai.com/auth/callback?dest=%2F'
		);
	});

	it('shows Control only with its grant (auth#47)', () => {
		expect(FLEET_APPS.find((a) => a.key === 'control')?.gated).toBe(true);
		const hubUrls = { ...urls, hub: '' };
		expect(keys(appSwitcher({ current: 'hub', urls: hubUrls, granted: {} }))).not.toContain('control');
		expect(
			keys(appSwitcher({ current: 'hub', urls: hubUrls, granted: { control: 'viewer' } }))
		).toContain('control');
	});

	it('lists the SIF demo, gated, right after SIF', () => {
		const i = FLEET_APPS.findIndex((a) => a.key === 'sif');
		expect(FLEET_APPS[i + 1]).toEqual({ key: 'sif_demo', label: 'SIF demo', gated: true });
	});

	it('shows the SIF demo only with its grant and its URL', () => {
		const demo = { ...urls, hub: '', sif_demo: 'https://sif-demo.sertantai.com' };
		const granted = appSwitcher({ current: 'hub', urls: demo, granted: { sif_demo: 'member' } });
		expect(keys(granted)).toEqual(['sif_demo', 'enforcement', 'compliance']);
		expect(granted.find((l) => l.key === 'sif_demo')).toEqual({
			key: 'sif_demo',
			label: 'SIF demo',
			href: 'https://sif-demo.sertantai.com/auth/callback?dest=%2F'
		});
		expect(keys(appSwitcher({ current: 'hub', urls: demo, granted: {} }))).not.toContain('sif_demo');
		expect(
			keys(appSwitcher({ current: 'hub', urls: { ...urls, hub: '' }, granted: { sif_demo: 'member' } }))
		).not.toContain('sif_demo');
	});

	it('in the demo itself: the demo leaves itself out, and SIF stays hidden without its grant', () => {
		const demo = { ...urls, sif_demo: 'https://sif-demo.sertantai.com' };
		const links = appSwitcher({ current: 'sif_demo', urls: demo, granted: { sif_demo: 'member' } });
		expect(keys(links)).toEqual(['hub', 'enforcement', 'compliance']);
	});

	it('trims a trailing slash from an origin', () => {
		const links = appSwitcher({ current: 'hub', urls, granted: { sif: 'member' } });
		expect(links.find((l) => l.key === 'sif')?.href).toBe(
			'https://sif.sertantai.com/auth/callback?dest=%2F'
		);
	});
});
