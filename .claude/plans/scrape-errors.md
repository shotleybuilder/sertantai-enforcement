# Plan: Scrape errors (GlitchTip triage) and 0.3.2

**Type:** `bugfix` · **Slug:** `2026-12-24-scrape-errors` · **Issues:** none (GlitchTip enforcement-backend 86, 87, 88, 94, 95, 97, 98); touches #28 (the MCA duplicate)
**Aim:** clear enforcement's 7 open prod errors at their causes, and ship the fixes as 0.3.2.

**Version:** `"0.4"`, Must row 3 ("GlitchTip triage").

## Context

GlitchTip has 7 open backend errors, all from 0.3.0 scheduled scrapes (2026-12-08 to 2026-12-16), each read with `glitchtip.sh show`:

| GT | Job | Cause (found) |
|---|---|---|
| 86, 87, 88 | NRW, weekly | `config/runtime.exs:210`: `String.to_atom(System.get_env("AI_ENRICHMENT_PROVIDER") \|\| "runpod")`. Stack's compose passes `AI_ENRICHMENT_PROVIDER=${…:-}`, an **empty string** (prod has no provider, RunPod or OpenAI key: checked by key presence only), so the provider is `:""` and `AI.Client.get_client/0` raises "Unknown AI provider". `NrwCoordinator` parses only through `NrwAiArticleParser`. |
| 94 | CAA | `CaaProsecutionScraper.extract_text_from_pdf/1` runs `System.cmd("pdftotext", …)`, and the image has no `pdftotext` (`:enoent`, raised as `Ash.Error.Unknown`) |
| 95 | MCA (×10) | `McaProsecutionProcessor.create_case_from_processed/2` creates a case that already exists (`agency_id has already been taken`, the unique identity), and logs each as an error |
| 97, 98 | HSE raw load | HSE has withdrawn the two cases: the store's current `case.json.gz` is `null`, while the earlier timestamped copy has the case. `RawLoader.load/3` matches `{:ok, %{} = detail}`, so `{:ok, nil}` is logged as a failure |

**Jason's choices (2026-12-24):** NRW falls back to the regex parser when AI is off; this session also releases and deploys 0.3.2.

## Approach

1. **AI off is a real state.**
   - `config/runtime.exs` (both blocks): read the provider through one helper. Blank or unset means `:none` in prod (`mock` in dev stays). `runpod`, `openai`, `ollama` and `mock` map to atoms, and anything else raises at boot with a clear message. No `String.to_atom` on env input.
   - `AI.Client.get_client/0`: `:none` returns a new `AI.Client.Disabled`, whose `complete/2` returns `{:error, :ai_disabled}` and whose `health_check/0` says so. Every AI caller (NRW, CAA, MCA, ORR, enrichment) then takes its existing error path instead of raising.
   - Add `AI.Client.enabled?/0`.
2. **NRW falls back to regex:** in `NrwCoordinator`, when `AI.Client.enabled?/0` is false (or the AI parse returns `{:error, :ai_disabled}`), parse with `NrwArticleParser.parse_article/1`. `NrwCaseProcessor.process_case/1` already takes its `ParsedCase`. Log the parser used once per run, at info.
3. **CAA:** add `poppler-utils` (which provides `pdftotext`) to the runner stage's `apt-get install` in `Dockerfile` (and `Dockerfile.debug`). `test-container.sh` gains a check that `pdftotext -v` runs in the admin image, if its structure allows a one-line check.
4. **MCA:** before creating, or on an `Ash.Error.Invalid` that `HSE.CaseProcessor.duplicate_error?/1` recognises, return `{:ok, :existing}` (counted as "existing", logged at debug), not an error. Updating known MCA cases stays out (that's #41's question for HSE).
5. **HSE raw load:** `RawLoader.load/3` treats `{:ok, nil}` for `case.json.gz` or `notice.json.gz` as `:withdrawn`. It's tallied in a new `withdrawn` count and logged at warning (not error), with the record's dir. Whether our copy of a withdrawn case should be archived is **a question for Jason** (a Findings row, not done here).
6. **Tests first for each** (ExUnit, saved fixtures, never a live site): the config helper (blank, unset, each name, an unknown name); `Disabled`; NRW with AI off uses the regex parser (the existing NRW fixtures); MCA duplicate gives `{:ok, :existing}`; the raw loader with a `null` case file gives `:withdrawn` and no error log.
7. **Release and deploy 0.3.2** as for 0.3.1 (the deploy process): your start gate (release, push, CI, build, local check, dev), then your prod gate (push, `--check-only` and the rollback line, pull, backup, pin, migrate, up, up admin, frontend, smoke, check-only).

## Scope

- **In:**
  - `config/runtime.exs`;
  - `lib/ehs_enforcement/ai/client.ex` and a new `ai/client/disabled.ex`;
  - `scraping/api/nrw_coordinator.ex`;
  - `scraping/mca/mca_prosecution_processor.ex`;
  - `scraping/hse/raw_loader.ex`;
  - `Dockerfile`, `Dockerfile.debug`;
  - tests under `test/ehs_enforcement/{ai,scraping/nrw,scraping/mca,scraping/hse}/`;
  - `docs-dev/ai/README.md` (AI off), CHANGELOG, the session doc and v0.4's row.
- **Out:**
  - turning AI on in prod;
  - archiving withdrawn HSE cases (it goes to you);
  - updating known cases (#41);
  - MCA's 2020 page 404 (the rest of #28);
  - any `/api` change.
- **Image roles:** admin (the scrapers, Oban and the raw load run there). The `Dockerfile` change reaches both images (one runner stage). **Cross-service:** none. Stack's compose is unchanged: blank stays "off". Stack is told that blank AI means off and that `poppler-utils` is now in the image.

## Pass rule (fixed)

1. Each cause has a test that fails before its fix and passes after (5 tests or groups).
2. The profile's Checks all pass.
3. 0.3.2 runs healthy in dev, then in prod (the deploy process' checks, your dev and prod checks); `pdftotext -v` runs in the prod admin container.
4. After the deploy, the 7 GlitchTip issues are resolved (marked in GlitchTip, on your go). None returns on the next run of its job; the jobs that run within the session window are checked, and the rest are named for the next session.
5. v0.4 Must row 3 ✅; the withdrawn-case question is in the Findings, with your answer or parked.

**The stop:**
- a fix needs a migration, or a change to a resource's identity or policy;
- the NRW regex parser fails its own fixtures (then it's skip-cleanly, back to you);
- `poppler-utils` adds more than 50 MB to the image;
- any deploy step fails;
- 4 hours pass.

## Todos

- Reproduce: a failing test for each cause (AI config and Disabled, NRW without AI, MCA duplicate, HSE withdrawn)
- Fix: AI off as a state (`runtime.exs` helper, `Client.Disabled`, `enabled?/0`)
- Fix: NRW regex fallback; MCA duplicate as existing; HSE `:withdrawn`
- Fix: `poppler-utils` in the image
- Verify: the profile's Checks; push (your go); CI green
- Verify: release 0.3.2, build, local check, dev (start gate)
- Verify: prod (prod gate); `pdftotext` in prod; GlitchTip resolved (your go)
- Close: Findings (withdrawn cases), stack told, session close

## Agents

`sertantai:summariser` (Haiku) for long test or log output, planned freely. No review or debug agents.

## Runs that write (each Jason's go)

- The pushes to GitHub.
- `release.sh 0.3.2` and the tag.
- The Docker builds and `push.sh`.
- `deploy-dev.sh` (it dumps the dev DB and migrates).
- Every prod stage.
- Resolving the GlitchTip issues.
- The message to stack.

## Time box

4 hours, including the deploy.

## Verification

- ExUnit for each cause, in both roles, plus the full Checks.
- `test-container.sh` for the image (and `pdftotext` in the admin image).
- In prod: the deploy's smoke and `--check-only`, `docker exec sertantai_enforcement_admin pdftotext -v`, then `glitchtip.sh issues enforcement` after the deploy and after any scheduled scrape in the window.
