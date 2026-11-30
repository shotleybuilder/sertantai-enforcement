// The admin app is a SPA behind the admin gate: nothing is prerendered or
// rendered on a server (admin-production-split.md §4.7)
export const ssr = false;
export const prerender = false;
