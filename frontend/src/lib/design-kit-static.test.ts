// The admin build serves static-admin/, not static/ (vite.config.ts), and drift.sh
// checks only static/. Both apps load /theme-init.js and /favicon.svg from
// app.html, so the admin copies must stay byte for byte the same as the tenant's.
import { describe, it, expect } from 'vitest';
import tenantInit from '../../static/theme-init.js?raw';
import adminInit from '../../static-admin/theme-init.js?raw';
import kitInit from './sertantai/theme-init.js?raw';
import tenantIcon from '../../static/favicon.svg?raw';
import adminIcon from '../../static-admin/favicon.svg?raw';

describe('the design kit static files', () => {
	it('serves the same theme-init.js in both builds as the kit copy', () => {
		expect(tenantInit).toBe(kitInit);
		expect(adminInit).toBe(kitInit);
	});

	it('serves the same favicon in both builds', () => {
		expect(adminIcon).toBe(tenantIcon);
	});
});
