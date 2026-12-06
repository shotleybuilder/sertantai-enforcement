import { page } from '$app/state';
import { toStore } from 'svelte/store';

// Kit 3 removed $app/stores. Its replacement, $app/state, is tracked by runes and
// templates but not by a legacy component's `$:` statements, so a legacy page
// that derives from the route params reads them through a store instead:
//   const params = routeParams();
//   $: id = $params.id;
// It updates on a navigation between two ids. Call it during component init:
// on the server, toStore reads page at once, and page is readable only while
// rendering.
export function routeParams() {
	return toStore(() => page.params);
}
