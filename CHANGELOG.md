# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [Unreleased]

### Fixed

- NRW cases get their court date more often. The reader now looks for the court date across the whole article, including one written with a weekday ("on Tuesday 24 May"), before it falls back to the article's publication date. It logs that fallback instead of making it silently (`dc20006b`, `b82b48c7`).
- For operators: an NRW article that has been taken down is now treated as missing and read from the web archive. Before, NRW's redirect to its news listing was read as the article, with the listing's newest date (`9d3a3cef`).
- One NRW case was a year out: its sentencing was 6 January 2025, not 2024. Two ORR prosecutions at Berkhampstead station (2015) are back, dated 24 April 2015, the date ORR announced the sentence (it published no court date). These reach users with the next release.

### Added

- For operators: `mix ehs.backfill_dates --audit-nrw IDS_FILE` re-reads the articles behind stored NRW cases and reports each one's date as confirmed, to correct, or a gap. It writes a CSV report, and changes nothing without `--apply`. Round-up articles covering several cases are never corrected automatically (`dc20006b`, `9d3a3cef`).

## [0.4.0] - 2027-01-01

The first release of the v0.4 line ("safe and correct"). Its other changes shipped in the 0.3.1–0.3.10 patches below:
- **End users:** correct offender totals and agencies (0.3.5, 0.3.7); `/reports` loading on its own, with an agencies page (0.3.6, 0.3.7); the tables on GridLite, with a totals strip (0.3.8); the layout standard (0.3.10); help pages at `/help`, and the legislation page's links filtering Cases and Notices (0.3.10).
- **Other apps and the auth contract:** auth contract v3's `role` and `org_kind` read (0.3.6).
- **Operators:** every fleet security floor met (0.3.1); the scrape fixes (0.3.2–0.3.9 and below); the scheduled-jobs log line and Oban 2.24's migration (0.3.9).

### Fixed

- SEPA fixed penalties given to one person on one date are now each kept. Before, they shared one record, so one penalty of each pair was missing (3 in the current register) and the kept one changed with every monthly run. Stored records keep their IDs. This finishes #31, whose monthly run on 1 January saved every change it found (`83a0b061`).
- For operators: the monthly OPSS run no longer reports each notice and case it already holds as a failure (310 errors on 1 January; GlitchTip ENFORCEMENT-BACKEND-G, H), and no longer creates an unattached offender for them (3 that day). Known records, archived ones included, are counted as existing (`0c3eebff`).

## [0.3.10] - 2026-12-31

### Added

- Help pages at `/help` (#60): how to get started, use the tables (search, filters, saved views), and find cases, notices, offenders, agencies, offences, legislation and reports. **Help** is in the header and the footer. The old Documentation page (`/docs`) now opens Help. Accounts, the team and app access stay in the Sertantai help.

### Changed

- For operators: the admin site uses the fleet layout (#52). Each page has one title row (its back link and tools there), forms are narrower and data tables full width. Overview is back in the admin header, and the Apps menu leads to the hub. The "Back to Admin" buttons are gone: Overview is in the header.

### Fixed

- On a law's page under Legislation, **View Related Cases** and **View Related Notices** now open Cases and Notices showing only the records that cite that law, with the law's title above the table and **Show all** to clear it. Before, they opened the whole table. For other apps: the cases and notices grid rows (`GET /api/grid/cases|notices/*`) gain one field, `legislation_ids` (`6bb7de09`, `2533a111`).
- For operators: every admin page fits a phone (390 px). Wide tables and tab rows scroll sideways inside their cards. Before, the duplicates and offender-review tables hid their right-hand columns, and the review tabs pushed the page sideways (#52).
- The data grids (cases, notices, offenders, offences, legislation) now use Sertantai's colours, and follow dark mode with the rest of the page (#52).

### Security

- Test tooling only: `ws` 8.23.4, past GHSA-rx28-c24h-x234 and GHSA-w7p6-25gg-jppr (high), with `minimatch` and `brace-expansion` patched. Nothing shipped used them (`4142c4d2`).

## [0.3.9] - 2026-12-30

### Added

- For operators: `docs/ai-processing.md`, the AI processing annex (#68). It lists enforcement's five AI features: enrichment, plus the CAA, MCA, NRW and ORR parsers. All are off in prod, and none goes on without its annex section, a sub-processor row and sign-off. NRW's weekly scrape uses its regex parser while AI is off.
- For operators: each scheduled job logs the fleet's standard line, `[scheduled] job=enforcement.<name> status=ok|skipped|failed duration_ms=<n>`, which stack's 07:00 digest reads (#56). The names are `hse_raw`, `ea`, `nrw`, `caa`, `opss`, `orr`, `mca`, `sepa`, `caa_undertakings`, `fra` and `metrics`. The old "Scheduled job <x> completed" lines stay for now. The AshOban workers are renamed to give those names, so before the deploy check that prod has no job in flight under an old worker name (`workbench.oban_jobs`, states available, scheduled, retryable or executing).

### Fixed

- For other apps (the hub): enforcement's tenant app asks the hub to refresh a session once, where it sometimes asked twice. When page-load calls went out with an expired access cookie and one 401 came back after the first refresh had finished, that call started a second refresh. Now it just retries with the new cookie. The Playwright run found it (#53).

- For operators: the weekly FRA scrape no longer fails in a week with no new notices. The register sends an empty result's record count as a number rather than text, and the scraper raised on it (GlitchTip ENFORCEMENT-BACKEND-F, 2026-12-30). An unreadable count now fails the run with its reason, instead of a crash.

- A case or notice that HSE takes off its register is now archived, so it leaves the published data at the next release. Before, it stayed live. For operators: the HSE raw load counts it as `withdrawn` and `archived`. A record with an AI enrichment is kept, with a warning. If HSE publishes an archived record again, it is counted as `returned` and left archived, where before it was logged as an error. Restore it with `:unarchive` if it should come back (`0529ddbd`).

### Changed

- For operators: Oban 2.24 and ash_oban 0.10.3 (held at 2.20 since #12). The release carries Oban's v14 migration, which adds the `suspended` job state in `workbench` and `public`; it runs at the deploy's `--migrate`, before the new admin image starts work. The cron and pruner settings use Oban 2.24's top-level keys; the schedules are unchanged (`2026-12-01-oban-2-24`).

### Removed

- For operators: Phoenix's own asset pipeline (`assets/`, the hex `tailwind`, `esbuild` and `heroicons` packages, `mix assets.*`), left over from the LiveView UI. Nothing rendered through it. The image build no longer downloads Tailwind or esbuild from GitHub, which stopped the 0.3.8 build on 2026-12-28 (`2026-12-28-retire-phoenix-assets`).

## [0.3.8] - 2026-12-28

### Added

- Signed in, the header has an Apps menu with a link back to the Sertantai hub (#52, `5dddb898`).
- The dashboard has a By regulator table: each regulator's cases and notices, its newest case and notice dates, and links to its cases and notices (`46f46710`).
- Cases and notices can be grouped, filtered on any column and saved as named views, and each row opens a detail panel with a link to the regulator's own page (`d22239c5`, `66803b43`).
- For other apps and operators: `GET /api/grid/cases/<kind>` and `GET /api/grid/notices/<kind>` serve both lists over GridLite's HTTP protocol (svelte-gridlite-kit#70), at most 500 rows a page. They need a hub session in the tenant image (`701a07e8`). `offenders`, `offences` and `legislation` are served the same way (`eeb35f02`). `GET /api/grid/<grid>/totals` is enforcement's own addition to the protocol: the count, and for cases the summed fines and costs, over the rows a descriptor selects (`ed074f06`).
- The cases page shows total cases, fines and costs above the grid. They follow its filters and search (`6fd3991e`).
- Offenders, offences and legislation can be grouped, filtered on any column and saved as named views, like cases and notices. Legislation titles link to their own page (`829e765e`).

### Changed

- Every page now has the same title row and width, from the Sertantai design kit (#52, `9a7d9871`, `718900d5`). The data tables (cases, notices, offenders, offences, legislation, all data) use the full width of the screen. Dashboard and report tools, such as the period select and Export CSV, sit in the title row. The report and legislation detail pages have a link back to their list, and the "Back to Dashboard" links are gone, since the header already has that.
- The dashboard shows all-time totals (cases, notices, fines, regulators) in place of the week, month and year figures, which read as zeros: regulators date cases by when the offence began, often years before the hearing. The section cards sit three to a row with their buttons lined up, and figures that were always zero are gone (`46f46710`).
- Agencies is in the main header menu (`92b24f44`).
- Cases and notices load a page at a time from the server, so the cases page no longer downloads every case first. Notices are no longer limited to 5,000 rows or to the last 12 months by default. They sort by their one date, whichever the regulator gives (`66803b43`, `c28caafd`).
- Offenders, offences and legislation load a page at a time from the server, so their pages no longer download the whole table first (`829e765e`).
- The dashboard's recent activity is a plain table, and an Offences card takes the All data card's place (`f27213f5`).

### Removed

- The All data page, which showed only the latest 100 cases and notices. Cases and Notices now hold every record; old links to `/data` open Cases (`f27213f5`).

### Fixed

- A regulator's View cases and View notices links now open the list filtered to that regulator, with a Show all button to clear it (`638c5af9`).
- FRA and SEPA notices, which carry only a notice date, are counted in the dashboard's recent figures and listed in its recent activity. Each regulator's counts on the dashboard no longer read 0 (`af8e4291`).
- Cases and notices no longer show View links that led to a missing page (`d22239c5`). Offenders and offences had them too; the row detail panel replaces them (`829e765e`).
- The offences list shows each offence's parent (case or notice), its reference and its severity, which were always blank (`eeb35f02`).

### Security

- Ash 3.43.1, ash_json_api 1.9.0 and mint 1.12.2 fix eight published advisories. The highest (EEF-CVE-2026-133554, high) let a request with no actor through some Ash policies. The others are field-policy disclosures and a CPU cost on oversized HTTP bodies (#69).
- For operators: `release.sh` and `build.sh` refuse to cut or build a release while any locked dependency has an advisory (#70).

## [0.3.7] - 2026-12-26

### Added

- An Agency Performance report at `/reports/agencies`: cases, total and average fines, notices and the share of cases for each regulator, with a CSV export.

### Fixed

- The Sector Analysis and Agency Performance cards on `/reports` led to missing pages. Sectors are in the Offenders report's Industry Analysis, so that card is merged into the Offenders card, and Agency Performance now opens the new report.
- Offenders no longer list a regulator they have no cases or notices from (#34, `b7eed019`). The EA, MCA and ORR scrapers added the regulator before saving the record, so a failed save left it behind; now the saved record adds it. In the working copy, 2,658 such regulators were removed, and the 884 offenders with no records at all were archived. The published copy changes with the next release, after the same clean-up runs in production.
- The monthly MCA scrape no longer fails and retries because the 2020 prosecutions page moved: it reads GOV.UK's new address, and a year whose page is gone is logged as a warning, not counted as an error (#28, `80a3b031`).
- The weekly FRA scrape asks only for the last 30 days, as scheduled, instead of the whole register (the date window was dropped before it reached the scraper), and skips notices with an impossible year, such as one dated 0026 (#32, `e9504fbb`). The one such notice in the working copy is archived.
- A scheduled scrape no longer fails, and is no longer retried 3 times, because one record in an otherwise quiet run had an error. A run fails only when its source couldn't be read or every record errored; otherwise it completes, and the errors are logged and counted. This applies to all the CAA, EA, FRA, MCA, NRW, OPSS, ORR and SEPA scrapes (#67, `ab431211`).
- Activating a scraping configuration profile in the admin failed whenever another profile existed; it now switches the others off (`330c9f71`).
- When a scraper's case or notice fails to save, the offender it created for it is no longer left behind: the offender is now made in the same transaction. Admin actions that record who acted (match reviews, release approvals, rejections, holds cleared and rollbacks) and the offender merge now always use the acting person or job, however the request was built (#29, `330c9f71`).
- Removed two bulk-create actions for cases and offences that always reported success as an error, and an unused historical EA scrape action. Nothing called them (#27, `50a0eaec`).

## [0.3.6] - 2026-12-26

### Fixed

- `/reports` shows the real case count, fines and charts when opened directly, not only after visiting `/cases` first. Its fine totals now add up correctly, the Top 10 Offenders and Enforcement by Agency charts show names, and the agency filter lists the agencies (#49).

### Security

- A session token whose tenant `role` is `viewer` is now refused (401), as auth's contract v3 requires: `viewer` is an app role only, and the tenant roles are `owner`, `admin` and `member` (#65, K17). Auth no longer issues such tokens. Enforcement doesn't read the new `org_kind` claim, since its data is the same for every account (K46 n.a.).

## [0.3.5] - 2026-12-25

### Fixed

- Offenders' total cases, notices and fines are now real on `/offenders`, `/reports/offenders` and the admin offender page. They are counted from each offender's live cases and notices, never stored, so they can't go stale. Before, all but a handful showed 0 and £0.

### Operators

- This release's migration drops the stored `total_cases`, `total_notices` and `total_fines` columns from `offenders`, and adds indexes on `cases.offender_id` and `notices.offender_id`, in both schemas. `--migrate` runs it; there is no backfill.

## [0.3.4] - 2026-12-25

### Security

- Error reports now redact fleet API keys (`sk_sert_…`) before they leave the app, in the backend and both frontends (#57).

### Fixed

- A page left open over a deploy now reloads once when it next navigates, instead of showing an error page (#66).
- SEPA: a penalty that SEPA changes now updates our notice, and the scrape counts it as updated. Before, the update was dropped silently (#31).
- SEPA: a costs recovery or undertaking for the same person on the same date as a penalty is now stored as its own notice. New ones get type-qualified IDs (`sepa_cr_…`, `sepa_und_…`). Those already stored keep their IDs and are still matched (#31).

## [0.3.3] - 2026-12-25

### Fixed
- HSE: a case that HSE changes now updates our copy when the raw store reloads it (#41). For the 431 HSE cases that share their ID with an EA case, the update never happened, but the load still counted it as updated. Every lookup of a known HSE case is now HSE's own, a successful update is counted as an update, and an update that fails is counted as an error. An update leaves the case's offences as they are.

### Operators
- Changed: `tools/hse-pull update` re-checks a case's details for 90 days after first sight (was 30), so HSE's later corrections reach the store; notices stay at 30 days (#41).

## [0.3.2] - 2026-12-24

### Fixed
- The scheduled scrapes no longer fail on prod's setup (GlitchTip enforcement-backend 86–88, 94, 95, 97, 98):
  - NRW: with no AI provider configured (`AI_ENRICHMENT_PROVIDER` unset or blank, as in prod), the news articles are parsed with the regex parser, where every run raised "Unknown AI provider";
  - CAA: the images now carry `pdftotext` (poppler-utils), which the CAA scraper needs to read its PDFs;
  - MCA: a prosecution already in the database is counted as existing, not logged as an error;
  - HSE raw load: a case or notice HSE has withdrawn (its current body is `null`) is counted as withdrawn and logged as a warning, not an error.

### Operators
- Changed: an unset, blank or `none` `AI_ENRICHMENT_PROVIDER` means AI is off (it was the provider `:""`, which raised); an unknown value raises, naming the setting. The raw load's summary has a new `withdrawn` count.
- Changed: the images are about 28 MB bigger (poppler-utils, without its recommends).

## [0.3.1] - 2026-12-24

### Operators
- Security: the backend clears every advisory open against it on 2026-12-24, 33 in its own libraries (#54, #55, #58; `72c222af`):
  - ash 3.42.1: 12 authorisation fixes, 4 of them high. Among them, bulk and atomic updates and destroys that skipped read policies, `authorize?: nil` turning authorisation off, and calculations reading through unauthorised relationships;
  - ash_phoenix 2.3.27: filter forms no longer bypass field policies;
  - phoenix 1.8.19: excessive memory use decoding socket messages (high);
  - phoenix_live_view 1.2.18 (from the 1.1 line): 4 advisories, including `dynamic_tag` cross-site scripting and skipped `on_mount` hooks;
  - plug 1.21.0: memory exhaustion from nested query keys and multipart headers; uploaded files were readable by every local user;
  - mint 1.12.1 and hpax 1.1.1: 9 HTTP/1, HTTP/2 and HPACK resource-exhaustion and leak fixes, and a certificate hostname check;
  - postgrex 0.23.1: numeric-encoding CPU exhaustion, and SCRAM channel binding that accepted a missing server signature;
  - decimal 3.2.1: CPU exhaustion in `Decimal.parse/1`.
- Security (dev only): usage_rules 1.3.0 fixes terminal escape injection in `mix usage_rules.search_docs`; tidewave moves to 0.9.2 (`bd27a4c1`).
- Changed: the images build on Erlang 29.2.1 and Node 26.15.1, on Debian `bookworm-20261218-slim` (was Erlang 29.1.3, Node 26.14.0, `bookworm-20261123-slim`); CI reads the same `.tool-versions` (`d22ffe94`).
- Changed: CI pulls Postgres from AWS's public mirror of the official image (Docker Hub refuses GitHub's runners), and skips pushes that change only docs (#62; `9dedb494`).

## [0.3.0] - 2026-12-07

### End users
- Changed: the site has the Sertantai look shared by every Sertantai app: the Moss brand, the Public Sans typeface, and one header and footer on every page. The header carries the main links once you're signed in, your account and role, and Sign In or Sign Out. Sign Out now signs you out of Sertantai through the hub, then takes you there (#50).
- Added: a dark theme. It follows your device's setting by default, and the header's switch picks system, light or dark for this browser. The `/reports` charts follow it (#50).

### Operators
- Changed: the admin site has the same header and footer, with its own links and sign-out through GitHub. Its pages are on the design tokens too, so they follow the light or dark theme; the app name in the header now leads to the overview, in place of an "Overview" link (#50).
- Changed: a frontend commit is refused while any page, component or stylesheet in `frontend/src` holds a raw Tailwind colour class (the hub's colour check, run locally by pre-commit; not in CI) (#50).
- Added: `docs-dev/DEVELOPMENT_WORKFLOW.md` explains how to run the admin site in dev (#50).

## [0.2.2] - 2026-12-07

### End users
- Security: the frontend moves to SvelteKit 3, Vite 8 and echarts 6, which clears every open Dependabot alert, including the three highs: SvelteKit's form-data denial of service, Vite's launch-editor issue and source-map-js. It also clears echarts' chart XSS and the Svelte SSR advisories. The pages and the `/reports` charts look the same (#48).

### Operators
- Security: the backend moves to ash 3.39.2, ash_sql 0.9.2 and yaml_elixir 2.13.0. This clears the Ash advisories of 2026-12-04: aggregates that skipped the read policies of the records they read (CVE-2026-140867), generic actions running their transaction hooks before authorization, aggregates read in the wrong tenant (CVE-2026-128360), and YAML alias expansion exhausting memory (CVE-2026-140436). No behaviour change: every policy check here is decided from the actor alone, so no aggregate or count is refused (#47).

## [0.2.1] - 2026-12-06

### Operators
- Fixed: the images carry their role (`ENFORCEMENT_ROLE`) at runtime, and a missing or different role refuses to boot. Before, a container started without it loaded no admin gate settings and refused every admin request with 403 (#46). `test-container.sh` now boots the images as prod does and checks it.
- Added: `scripts/maintenance/prod-copy/` (`dump.sh`, `restore.sh`), the copy of the dev working data into prod, with its post-checks; the dump leaves out the release history, so prod's first release is a full one. `scripts/deployment/rehearse-cutover.sh` rehearses the copy, the boot and a full release against a throwaway Postgres.
- Added: `mix ehs.renormalise_offenders` re-writes stored offender names under the current rule and merges the twins that collide (#37).
- Changed: the admin image no longer starts the JWKS client (only the tenant verifies hub sessions), and the deprecated Logger `:backends` warning is gone.

### End users (admin)
- Fixed: after GitHub sign-in the admin site lands on the releases page, not Phoenix's welcome page (#45).
- Fixed: every admin page reaches its API in prod (most called `localhost`), and an expired sign-in returns to GitHub sign-in.
- Security: the admin API refuses unsafe requests from another site's `Origin`.

## [0.2.0] - 2026-12-04

### End users
- The notices page opens on the last 12 months. Changing a filter asks the server, which counts the matches first: up to 5,000 are shown; over that, the page says how many match and asks you to narrow the filters, keeping the current results. Clear goes back to the last 12 months. The other tables load whole, as before, and a reload after no new release is answered from the browser's cache. (Session `2026-12-04-drop-electric`.)

### Other apps
- Removed: `GET /api/electric/v1/shape`. Added: `GET /api/tables/:table` (cases, offenders, offences, legislation) and `GET /api/notices?from=&to=&agency=&type=&q=` (`{count, capped, rows}`), both behind the hub session in the tenant image, with an `ETag` by release. nginx should gzip `application/json` on `/api/`; `ROUTING_ARCHITECTURE.md` follows. (Session `2026-12-04-drop-electric`.)

### Operators
- Removed: the Electric container, its role (`enforcement_electric`), publication and slot, `ELECTRIC_URL` and `ELECTRIC_SECRET` (no longer required at boot), and `deploy-prod.sh --electric-restart`. Postgres needs no logical replication for enforcement. (Session `2026-12-04-drop-electric`.)
- Releases no longer hold whole tables in memory: the draft, the checks, Publish and Rollback work 1,000 rows at a time. At 87,000 rows each phase peaks at most +341 MB (was up to +2 GB), so the admin container can run with a 1g memory limit. Results are unchanged. (#38, session `2026-12-02-release-streaming`.)
- The HSE raw loader treats the store as untrusted input: an index line whose path isn't `cases/<id>/<file>` or `notices/<id>/<file>` is skipped and logged, a file may inflate to at most 16 MB, and an index line may be at most 64 KB. (stack#13.)
- The admin image loads HSE cases and notices hourly from the raw store that `tools/hse-pull` pushes to the VPS: set `HSE_RAW_STORE` to its read-only mount (stack#13); without it the job skips. `mix hse.raw_load [--from-start]` loads or reloads by hand. A migration adds `raw_store_cursors`. The live HSE scrape schedules are switched off (`config :schedules_off`), since prod can't reach HSE. (#18, session `2026-12-03-hse-raw-load`.)
- Fixed: re-scraping an HSE case that already exists updates it instead of failing (`46ec655d`).
- Deploys use the fleet's staged `deploy-prod.sh`, with enforcement's settings in `deploy-prod.conf`. The admin container is the shared script's second backend (`--up admin`, `--logs admin`; #44). Enforcement's extra stages are in `deploy-prod.local.sh`:
  - `--migrate`, because the images don't migrate on start;
  - an Electric restart (removed 2026-12-04, with Electric).
- `deploy-dev.sh` puts a tag on the dev stack before prod.
- The tenant frontend is built from a tracked `frontend/.env.production`, and its source maps are uploaded to GlitchTip.
- The admin SPA ships inside the admin image.
- (Admin split step 8b, #18. The first prod run is the cutover.)

## [Removed] - 2025-11-24 - Airtable Integration

The legacy Airtable integration has been completely removed. The project now uses PostgreSQL as the single source of truth, with data populated via web scraping (HSE, EA, SEPA, NRW agencies).

### Removed
- **Airtable API integration modules** (17 files, ~1,500 LOC)
  - `lib/ehs_enforcement/integrations/airtable/*` - All Airtable integration code
  - `lib/ehs_enforcement/sync/airtable_importer.ex` - Airtable sync module

- **Legacy HSE modules** (2 files, ~300 LOC)
  - `lib/ehs_enforcement/agencies/hse/breaches.ex` - Legacy breach processing
  - `lib/ehs_enforcement/agencies/hse/notices.ex` - Legacy notice processing

- **Import scripts** (10 files, ~600 LOC)
  - `scripts/data/airtable_import.sh`
  - `scripts/data/airtable_sync.sh`
  - `scripts/data/clean_and_reimport.exs`
  - `scripts/data/import.exs`
  - `scripts/data/import_1000_cases.exs`
  - `scripts/data/import_1000_notices.exs`
  - `scripts/data/import_1000_records.exs`
  - `scripts/data/test_notice_import.exs`
  - `scripts/data/offender.exs`
  - `scripts/data/update_offender_fields.exs`

- **Database schema changes**
  - Cases: `airtable_id` field removed (Oct 2025, migration 20251022071558)
  - Notices: `airtable_id` field removed (Nov 2025, migration 20251124124617)

- **Configuration**
  - Removed `:airtable_client` config from `config/test.exs`
  - Removed `AT_UK_E_API_KEY` environment variable requirement

### Impact
- ✅ **5 DOS.StringToAtom security warnings eliminated**
- ✅ **~2,400 lines of legacy code removed**
- ✅ **Simplified data architecture** - PostgreSQL is now single source of truth
- ✅ **Reduced dependencies** - No Airtable API dependency

### Migration Notes
- **Cases**: Already migrated from `airtable_id` to `case_reference` (October 2025)
- **Notices**: `airtable_id` column dropped from database
- **No impact on active features**: All Airtable code was legacy/unused
- **Data source**: Web scraping via `EhsEnforcement.Scraping.*` modules
- **UI**: Svelte 5 frontend with Phoenix backend API

### Documentation
- Archived Airtable documentation to `docs-dev/archive/airtable/`
- Updated README.md and CLAUDE.md to reflect PostgreSQL-only architecture
- Removed Airtable references from development setup instructions

### Related
- Session doc: `.claude/sessions/AIRTABLE-REMOVAL-PLAN.md`
- DOS analysis: `.claude/sessions/DOS.md`
- Security fixes: `.claude/sessions/2025-11-23-fix-validation-failures.md`
