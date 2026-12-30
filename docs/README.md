# Enforcement docs

Docs for the people who run and develop sertantai-enforcement: operators, admins and sessions. The standard is the hub's `devkit/docs/README.md` (#59, 2026-12-30). Most developer docs (architecture, AI, testing, scraping) are in `../docs-dev/` (index: `docs-dev/README.md`). Working rules are in `CLAUDE.md`.

## Runbooks

- [`runbooks/`](runbooks/): operating and deploying
  - [production-env-checklist.md](runbooks/production-env-checklist.md): the prod environment variables, by service

## Reference

- [ai-processing.md](ai-processing.md): the AI processing annex, covering all five AI features, their data and what's needed before any goes on (#68)
- [database-setup.md](database-setup.md): the dev database (`sertantai_enforcement_dev` on :5434) and Docker
- [`admin_guides/`](admin_guides/): admin guides to scraping, cases, notices and configuration (2025; some predate the HSE API move and the admin split)
- [`user-guides/`](user-guides/): what the FRA, NRW and SEPA data are, and their sources

## Archive

- [`archive/`](archive/): superseded docs, kept for history and frozen. It holds 2025 bug reports and specs for the old HSE scraper and the ElectricSQL sync, the old Docker setup, the 2025 docs index, the template guide and the iex notes.
