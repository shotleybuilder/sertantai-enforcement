import { defineEnvVars } from '@sveltejs/kit/env';

// Kit 3 replaced $env/static/public: the public variables are declared here and
// imported from $app/env/public. `static` inlines the build-time value, as
// $env/static/public did; both apps (tenant and admin) share them. The values
// come from .env in dev and CI, and from the Dockerfile's build args.
export const variables = defineEnvVars({
	PUBLIC_API_URL: {
		public: true,
		static: true,
		description: "This app's backend (Phoenix), e.g. http://localhost:4002"
	},
	PUBLIC_HUB_URL: {
		public: true,
		static: true,
		description: "The hub's frontend (sign-in), e.g. http://localhost:5173"
	},
	PUBLIC_HUB_API_URL: {
		public: true,
		static: true,
		description: "The hub's API (session refresh), e.g. http://localhost:4006"
	}
});
