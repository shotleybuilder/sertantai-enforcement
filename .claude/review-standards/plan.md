# Plan Standard

For an implementation plan, or a session's Todo plus its build notes, before building starts.

Session docs grow as the work goes. So check a session's Todo as a whole only for scope and order. Hold each item to the full standard before that item is built: its design notes, its files and its done check must exist by then. Items not yet reached that are only named are not findings.

## Rule

A plan passes if a fresh Claude session that has never seen the conversation could carry it out and get it right first time. It should not have to guess, ask or make a design choice of its own.

## The zero-decision rule

The plan fails if the builder has to choose anything that shapes the result. That includes an `/api` route, its pipeline or its response shape; an Ash resource, action, attribute or policy; a scraper's source, parsing or rate limit; a Svelte route, store or component boundary; where the frontend keeps session state; a config key or env var (backend or frontend `PUBLIC_*`); how an edge case is handled; or what is in scope. Each such choice is either made in the plan or listed as an open question for Jason **before** building.

## Steps

- The work is split into steps that each leave the backend compiling, the frontend type-checking, and the tests passing.
- Each step names the files it creates or changes, backend and frontend.
- The steps follow the agreed order. None is dropped or merged without saying so.

## Tests and checks

- Named test cases: the normal case and the edge cases, including the negative cases (no cookie, expired or forged JWT, unknown `kid`, non-admin on an admin route, JWKS unreachable, a malformed regulator page).
- Which layer each is tested at: ExUnit controller or resource test, scraper fixture test, Vitest, or Playwright.
- How each step is shown to work: which tests, and for flow changes, a dev check (the browser on `localhost:5174` against Phoenix on `:4002`, sign-in through the hub on `:5173`) with the expected result.

## Runs, data and environments

- Every run that writes is listed with what it writes: a migration (`mix ash.codegen`, `mix ash.migrate`), a dev DB restore or reset, a seed or import, a scrape into the dev DB, a Docker image build or push. Each is marked "ask Jason first". The dev DB is `sertantai_enforcement_dev` (:5434, volume `sertantai-enforcement_postgres_data`), never `ehs_enforcement_dev`.
- Prod is never touched by the plan unless a step says so explicitly, through `scripts/deployment/`, with a rollback.
- Who else needs telling: auth (claims or JWKS enforcement reads), the hub (its enforcement tile, sign-in, test accounts), infrastructure (stack nginx, env vars, `docs/ROUTING_ARCHITECTURE.md`), and the other apps if a shared route or link changes.

## Also flag

- A step whose done-state can't be checked.
- Work outside the plan's scope that should be its own session.
