import { page } from '$app/state';
import { toStore } from 'svelte/store';

// Kit 3 removed $app/stores. Its replacement, $app/state, is tracked by runes and
// templates but not by a legacy component's `$:` statements, so a legacy page
// that derives from the route params reads them through this store instead:
// `$: id = $params.id`. It updates on a navigation between two ids.
export const params = toStore(() => page.params);
