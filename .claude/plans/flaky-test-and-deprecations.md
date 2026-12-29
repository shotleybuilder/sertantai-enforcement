# Plan: Flaky test and CI deprecations (new session `2026-12-29-flaky-test-and-deprecations`)

**Type:** `bugfix` · **Version:** `"0.4"`. It serves two Should rows: "#11 the flaky `OrrAiPdfParser` test" and "The deprecations CI shows since the toolchain move".
**Aim:** close #11 with proof, and leave CI with no deprecation warnings that come from this repo.

## Context

Exploring found that both rows are mostly done already, or have changed shape:

- **#11 was fixed on 28 Nov but never closed.** `2e384dcf` ("test: load modules before function_exported? asserts") added `Code.ensure_loaded!(OrrAiPdfParser)` (`orr_ai_pdf_parser_test.exs:126`). The other `function_exported?` uses in `test/` load their module first, except one:
  - `test/ehs_enforcement/enforcement/dead_bulk_actions_test.exs:18-21` has 4 `refute function_exported?(…)` with no load;
  - a refute on an unloaded module always passes, so the test can't fail even if the dead functions came back;
  - this is the issue's second acceptance point.
- **The deprecations row is out of date:**
  - the `xref: [exclude: …]` is gone from `mix.exs`;
  - the yamerl `catch` warning no longer appears (yaml_elixir 2.14.0 came in this morning);
  - the latest CI run (`542ec804`) shows these instead:
    - **from our workflow:** "Node.js 20 is deprecated" for `actions/checkout@v4` and `actions/cache@v4` in `.github/workflows/ci.yml` (3 checkouts and 2 caches). `setup-node@v4` and `erlef/setup-beam@v1` aren't named;
    - **from deps (upstream, nothing to do here):** type-checker warnings in `ash_cookie_consent` (`get_session/2`, `merge_consents/2`), `ash_json_api` (`router.ex:39`) and `sentry` (`metrics.ex:120`);
    - **expected:** the "redefining module …Migrations…" lines, from the two-pass migrate.
- The latest releases are checkout v7.0.1, cache v6.1.0 and setup-node v7.2.0; the v5 lines of checkout and cache already run on node24. The hub's own `ci.yml` also pins `checkout@v4`. The devkit has no CI action standard (`devkit/ci/` holds only `changed-parts.sh`), so `ci.yml` is this repo's own file.

## Approach

1. **#11:**
   - add `Code.ensure_loaded!` for `EhsEnforcement.Enforcement` and `Case` in `dead_bulk_actions_test.exs`, so the refutes mean something;
   - then run the ORR parser test 10 times with random seeds (the issue's loop), plus the full suite twice with random seeds.
2. **CI:**
   - in `ci.yml`, move `actions/checkout` and `actions/cache` to their current majors (v7 and v6), and `actions/setup-node` to v7;
   - first read the release notes for each major in between, against how we use them: plain checkout, `fetch-depth` if set, the cache `key`/`path` and `restore-keys`, and setup-node's `node-version-file` or cache;
   - if a major's breaking change touches our usage, take the newest major that doesn't, at least the node24 one (v5);
   - leave `erlef/setup-beam@v1`, which isn't flagged.
3. **Roadmap:**
   - rewrite the deprecations row so it says what was found (xref and yamerl gone; the Node 20 actions fixed here; the dep type-warnings upstream), then tick it;
   - tick #11's row.
4. **Hub heads-up**, parked for you: the hub's `ci.yml` and `fleet-status.yml` pin `checkout@v4`, which carries the same Node 20 deprecation fleet-wide. I won't touch the hub.

## Scope

- **In:**
  - `test/ehs_enforcement/enforcement/dead_bulk_actions_test.exs`;
  - `.github/workflows/ci.yml`;
  - `.claude/versions/v0.4.md`;
  - the CHANGELOG, only if something qualifies; probably none, since it's tests and CI only.
- **Out:**
  - the dep warnings (upstream);
  - `lib/`;
  - the hub's workflows;
  - the "redefining module" lines.
- **Image role:** none (tests and CI). **Cross-service:** none. The hub heads-up is a message, not an edit.

## Pass rule

1. `orr_ai_pdf_parser_test.exs` passes 10 of 10 runs with random seeds, and the full admin suite passes twice with random seeds.
2. `dead_bulk_actions_test.exs` loads its modules before its refutes, and passes.
3. CI on the pushed commit is green, and its annotations have no "Node.js 20 is deprecated" warning.
4. The profile's backend checks pass. The frontend is untouched.

**The stop:**
- the flake reappears even with the module loaded (then the cause is something else);
- an action's new major needs a workflow restructure beyond version pins;
- the time box reaches its halfway point.

## Todos

- Build: `dead_bulk_actions_test` loads its modules before the refutes
- Verify: the ORR parser test ×10 random seeds; the full suite ×2 random seeds
- Build: `ci.yml` actions to current majors (release notes read; checkout, cache, setup-node)
- Verify (after Jason's push go): CI green with no Node 20 deprecation annotation
- Build: roadmap rows (deprecations row rewritten to what was found; both ticked)
- Close: `/sertantai:session-close`; on Jason's go, comment on and close #11 with `2e384dcf` and this session's commit

## Agents

`sertantai:summariser` for the long CI log, if needed. No review agents.

## Runs that write

- Commits by path.
- **Your go:** the push, which is needed to see CI's annotations, and the #11 comment and close.
- The hub heads-up message, on your go.
- No DB writes, no images, no deploy.

## Time box

45 minutes.

## Verification

- `for i in $(seq 10); do mix test test/ehs_enforcement/scraping/orr/orr_ai_pdf_parser_test.exs --seed $RANDOM; done`
- `mix test --seed $RANDOM`, twice.
- After the push: `gh run view` annotations, through the check-runs API, have no Node.js 20 warning.
