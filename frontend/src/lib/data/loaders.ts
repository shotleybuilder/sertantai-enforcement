/**
 * The whole-table loaders the pages use (session 2026-12-04, HTTP loads).
 * Cases fill the shared `casesStore`, which `$lib/query/cases` reads.
 */

import { casesStore } from '$lib/stores/cases';
import type { Case, Offender, Offence, Legislation } from '$lib/db/schema';
import { tableLoader } from './tables';

export const cases = tableLoader<Case>('cases', casesStore);
export const offenders = tableLoader<Offender>('offenders');
export const offences = tableLoader<Offence>('offences');
export const legislation = tableLoader<Legislation>('legislation');
