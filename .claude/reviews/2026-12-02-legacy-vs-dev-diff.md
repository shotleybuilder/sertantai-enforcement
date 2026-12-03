# Legacy prod dump vs dev workbench: diff report (2026-12-02)

Recovered 2026-12-03 from the agent's transcript (session `2026-12-02-hse-raw-pull`, Findings 1); its scratchpad copy was deleted. Input for 8d's data-source decision (`2026-12-01-admin-split-cutover`).
## 5. Conclusion first

Dev is NOT a strict superset of legacy. Dev was built from legacy (same UUIDs for all 6,288 legacy cases, same
offender ids for 22,774 of 22,801) and then grew: 7 agencies' cases, 8 agencies' notices, offences, legislation.
For cases it IS a superset (6,288 of 6,288 legacy cases are in dev, field-for-field identical except 15 offender
re-links and 2 breach texts that dev filled). For notices it is not:

Lost if prod were loaded from dev instead of migrating legacy (notices only; cases lose nothing):
1. 3,548 real HSE notices (regulator_id 9-digit 3xxxxxxxx, hse.gov.uk URLs): 1,730 dated 2019-04..2024 and 1,818
   dated 2025-01..2025-09. Dev's HSE notice scrape effectively stops Nov 2024 (dev has 24 HSE notices dated 2025+).
   These are real, newer-than-dev data, inserted 2025-08..2025-11.
2. 3,633 EA notices not in dev: 3,139 dated 1998-2015 (2,707 with small-integer ids 2..9999, 926 with 1000xxxx ids
   mostly pre-2016; dev EA notices start 2016), plus 494 dated 2016-2025 (154 in 2016-18, 332 in 2019-24, 8 in 2025).
3. 657 EA notices that share the same regulator_id (same register URL) in both copies but carry different
   notice dates, legal sections, event references (380 legacy later, 277 earlier). Cannot tell which side is right
   without the EA site; flag for a merge rule, do not auto-pick.
4. Junk to NOT carry: 3,333 legacy notices filed under agency HSE with type "Enforcement Notice", no URL, EA-style
   ids: 2,743 of their regulator_ids also exist in legacy EA notices. These are EA notices mis-attributed to HSE.
   (2,392 small-int ids 1998-2014; 941 1000xxxx ids 2004-2024.) Dev has 0 HSE "Enforcement Notice" rows.
5. Minor: 26 legacy offenders whose id is absent in dev (all referenced by something; most are re-linked/merged in
   dev; 15 cases re-pointed). 1,919 legacy offenders differ from dev only by name normalisation ("&" became "and").
6. Legacy-only tables: 1 users row (github_login shotleybuilder, admin), 1 user_identities, 6 tokens, 1
   scraping_configs, 10,111 Case events (2025-08..10) vs dev 1,536 events, 118 scrape_sessions (dev 71),
   146 processing_logs (dev 10), 9 metrics (dev 51).

A merge must: keep dev as base; add legacy notices from groups 1 and 2 (identity key for HSE: regulator_id, for EA:
use event reference + date + registration id because registration id alone collides); resolve the 657 EA
conflicts; exclude the 3,333 mis-attributed HSE rows; map agency by code (agency uuids differ? legacy agencies
table has only hse, ea).

## 1. Per agency counts

Legacy (2 agencies; 3,881,798 rows total, 3,802,065 of them oban_jobs, all discarded scheduler junk):

| agency | cases | case action dates | latest case inserted | notices | notice dates | latest notice inserted | offenders (via case/notice) |
|---|---|---|---|---|---|---|---|
| hse | 6,255 | 1975-01-01..2024-06-17 | 2025-08-11 | 35,411 | 1998-11-02..2025-09-26 | 2025-11-11 | 22,078 |
| ea | 33 | 2023-01-12..2023-11-10 | 2025-10-22 | 4,779 | 1998-11-02..2025-08-21 | 2025-11-11 | 2,474 |
| total | 6,288 | | 2025-10-22 | 40,190 | | | 22,801 (254 orphans) |

Legacy offences: 0. Legacy legislation: 0.

Dev workbench (cases incl. 23 archived HSE?? see note; notices 0 archived):

| agency | cases | action dates | latest case inserted | notices | notice dates | latest notice inserted | offenders | offences |
|---|---|---|---|---|---|---|---|---|
| hse | 6,309 | 1975-01-01..2025-10-20 | 2026-12-01 | 31,901 | 2019-04-23..2026-10-23 (action date) | 2026-12-01 | 20,038 | 13 |
| ea | 605 | 2004-01-08..2023-11-13 | 2026-11-29 | 1,193 | 2016-01-06..2025-09-23 | 2025-12-17 | 1,298 | 956 |
| nrw | 125 | 2018-11-05..2025-10-14 | 2026-11-29 | 0 | | | 114 | 0 |
| orr | 83 | 2000-05-10..2022-05-26 | 2025-12-03 | 12 | 2023-12-20..2025-07-14 | 2025-12-01 | 60 | 0 |
| mca | 38 | 2010-08-26..2024-12-10 | 2025-11-30 | 0 | | | 38 | 0 |
| caa | 32 | 2017-04-04..2025-03-20 | 2025-12-02 | 34 | 2011-02-09..2023-07-26 | 2025-12-02 | 60 | 0 |
| opss | 3 | 2024-03-14..2024-11-22 | 2026-11-30 | 345 | 2022-01-05..2025-09-12 | 2026-11-30 | 339 | 0 |
| fra | 0 | | | 14,370 | 2026-08-25..2026-11-05 (one 0026 typo) | 2026-11-30 | 8,163 | 0 |
| sepa | 0 | | | 206 | 2019-08-02..2026-09-14 | 2026-11-29 | 171 | 0 |
| other 7 (niea fsa ico cqc dwi gc onr) | 0 | | | 0 | | | 0 | 0 |

Counts above exclude archived rows (cases 7,218 raw vs 7,195 live; 23 archived); the raw per-agency case counts in
the overlap section include archived rows. Dev offenders: 33,622 (553 archived). Dev offences 969, legislation 2,453.

SQL: legacy `select a.code, count(*) ... from cases c join agencies a on a.id=c.agency_id group by 1`, likewise
notices; dev: same against workbench.* with `archived_at is null`. Offenders per agency:
`count(distinct offender_id)` over the union of the agency's case and notice offender_ids.

## 2. Overlap by natural key

Keys: cases and notices (agency code, regulator_id) (unique in both; no duplicates in either). Offenders:
normalized_name (also id). Agencies matched by code.

| type | agency | legacy | in both | legacy only | dev only |
|---|---|---|---|---|---|
| cases | hse | 6,255 | 6,255 | 0 | 54 |
| cases | ea | 33 | 33 | 0 | 572 |
| cases | nrw orr mca caa opss | 0 | 0 | 0 | 142, 86, 39, 34, 3 |
| notices | hse | 35,411 | 28,530 | 6,881 | 3,371 |
| notices | ea | 4,779 | 1,146 | 3,633 | 47 |
| notices | fra opss sepa caa orr | 0 | 0 | 0 | 14,370; 345; 206; 34; 12 |
| offenders | all | 22,801 | 22,774 by id; 20,882 by normalized_name | 27 by id; 1,919 by name | 10,848 by id; 12,741 by name |

Legacy-only characterisation:
- HSE notices 6,881 = 3,548 real HSE (see conclusion item 1) + 3,333 mis-attributed EA "Enforcement Notice" rows.
- EA notices 3,633 = 2,707 old small-int ids (1998-11..2014-12) + 926 1000xxxx ids (2004-11..2025-08).
- No test data seen; no duplicate keys. Legacy dev-only dates: legacy HSE cases end 2024-06-17; dev adds 54 HSE cases
  to 2025-10-20 (scraped 2025-11..2026-12).
- Legacy-only offenders: mostly name-normalisation differences, same ids exist in dev (1,893 of 1,919 by id).

Example keys: HSE notices 315223543, 315097156, 315161026, 314725171 (real, 2025); HSE mis-attributed 10000690
(2020-03-03); EA 92, 939, 1260, 3667 (2004-2010), EA 10002155, 10001365.

SQL (notices, executed in the throwaway after loading dev CSVs as schema dev):
```
select la.code, count(*) legacy, count(d.regulator_id) both
from notices c join agencies la on la.id=c.agency_id
left join (select distinct da.code, n.regulator_id from dev.notices n join dev.agencies da on da.id=n.agency_id) d
  on d.code=la.code and d.regulator_id=c.regulator_id group by 1;
```
(cases: same shape; offenders: `exists (select 1 from dev.offenders d where d.normalized_name=l.normalized_name)`).

## 3. Differences on records in both

Cases (6,288 joined; every id identical): fine, costs, action/hearing dates, result, URLs, function, case_reference,
inserted_at all 0 differences. Differences: offender_id 15 (dev re-linked to a name-normalised/merged offender,
e.g. legacy "ESSAR OIL (UK)LTD" to "Essar Oil (UK) Limited"); offence_breaches 2 (legacy null, dev filled, updated
2025-12-18). Dev equal or newer. Legacy newer on none (updated_at).

HSE notices (28,530 joined; ids all differ, dev re-scraped): dev richer. notice_body: legacy has it on 614, dev on
all 28,530 (27,916 where legacy null). url: legacy null on 27,916, dev has all. regulator_function and
offence_breaches: legacy empty, dev filled (28,530 each). compliance_date differs 20,225 (dev filled). dev
notice_status filled on 19,937. offender_id differs 958 (dev re-linked). notice_date/operative_date equal.

EA notices (1,146 joined): see conflict item 3 in the conclusion: 657 differ in notice_date and offence_action_date
(identical between the two fields in each copy), 604 in legal_section, 650 in regulator_event_reference, 267 in
environmental_impact, 664 in offender. Same register URL, different content (e.g. 10001051: legacy 2017-02-21,
S34(5) event 53603; dev 2018-07-25, Regulation 38(2) event 67979). 489 agree on id+date+event_ref. Legacy
inserted 2025-11-04, dev 2025-12-03..17 (dev scraped later; looks more current but unverifiable offline).

Offenders (22,774 same-id): total_cases, total_notices, total_fines, postcode, local_authority, industry, CRN,
address all equal; only name differs (1,894: "&" to "and"; normalized_name changed). Dev has more enrichment:
sic_code 17,470 vs 16,191, address 13,504 vs 4,628, company reg number 381 vs 374.

## 4. Other legacy-only data

| table | legacy rows | dev | verdict |
|---|---|---|---|
| oban_jobs | 3,802,065 (7.8 GB, 3.8M discarded ScheduledScrape/WeeklyScrapeDeep jobs, newest 2026-12-02) | 7,214 | leftovers; do not carry |
| events | 10,111 (Case, 2025-08-11..10-22) | 1,536 | audit trail; low value |
| users / user_identities | 1 / 1 (GitHub shotleybuilder, admin, last login 2025-11-07) | none (no local login since 2026-11-29) | obsolete |
| tokens | 6 | none | expired auth leftovers |
| scrape_sessions | 118 | 71 | history; optional |
| processing_logs | 146 (hse 71, ea 75) | 10 | history; optional |
| metrics | 9 (week/month/year to 2025-10-22) | 51 | regenerated; skip |
| scraping_configs | 1 | 0 | config; check values, trivial |
| sync_*, ehs_sync_*, simple_sync_sessions, case_processing_logs, scraped_cases, consent_settings, offences, legislation | 0 | | empty |

No enrichments, legislation links or offences exist in legacy. Dev-only: offences 969 (956 EA, 13 HSE),
legislation 2,453, offender_match_reviews/enrichments (0), releases 4, release_items 369,148.

## Method notes
- Restore: pg_restore of the dump into container enf-diff-legacy finished with an empty error log.
- Dev read with `SET default_transaction_read_only = on`; exported to csv in the scratchpad (dev_*.csv, no prod data
  leaves the container), loaded into schema `dev` of the throwaway DB. In the throwaway I also created
  public.dev_keys_n (distinct dev notice keys) and temp views.
- Legacy archived_at does not exist; dev archived rows (23 cases, 553 offenders) were included in the raw overlap
  but have no effect on the numbers above (none of the 6,288 joined cases are archived in dev).
