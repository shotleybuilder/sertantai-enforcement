// Sertantai design kit: sets the user's chosen theme before the page paints, so
// there is no flash of the wrong theme. Master: sertantai-hub
// devkit/design/theme-init.js. Each app serves a copy as /theme-init.js
// (frontend/static/) and loads it from app.html before %sveltekit.head%:
//   <script src="/theme-init.js"></script>
// A file, not an inline script, so a Content-Security-Policy needs no hash.
// The value is written by theme.ts; anything else means "follow the system".
/* global window, document */
(function () {
	try {
		var value = window.localStorage.getItem('sertantai-theme');
		if (value === 'light' || value === 'dark') {
			document.documentElement.setAttribute('data-theme', value);
		}
	} catch {
		// Storage blocked (private mode, policy): follow the system setting.
	}
})();
