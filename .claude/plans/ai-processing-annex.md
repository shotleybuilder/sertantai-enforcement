# Plan: AI processing annex (new session `2026-12-29-ai-processing-annex`, #68)

**Type:** `ops` · **Version:** `"0.4"`, the Should row "#68 the AI processing annex" (`.claude/versions/v0.4.md:45`)
**Aim:** enforcement's AI features are all listed in `docs/ai-processing.md` from the hub's template, and the prod provider is confirmed off, by a read.

## Context

- **The brief (#68, from the hub):** list every AI feature in `docs/ai-processing.md` from `sertantai-hub/devkit/ai/templates/ai-annex.md`, under `devkit/ai/policy.md`. No feature that uses personal data goes on until its section is complete, its provider is in stack's `subprocessors.md`, any transfer risk assessment (TRA) is done, the provider's commitments are checked, and Jason has signed it off.
- **There are five features, not one.** All of them go through `AI.Client.get_client/0`, with one provider setting (`AI_ENRICHMENT_PROVIDER`):
  1. **Enrichment** (`AI.EnrichmentService`): summaries, tags and links for cases and notices. **It has no caller**: nothing in `lib/` calls it, and `enrichments` is empty in dev (both schemas).
  2. **The CAA PDF parser** (`scraping/caa/caa_ai_pdf_parser.ex`): reads the prosecutions PDF into cases.
  3. **The MCA PDF parser** (`scraping/mca/mca_ai_pdf_parser.ex`, through `McaCoordinator`).
  4. **The NRW article parser** (`scraping/nrw/nrw_ai_article_parser.ex`): when AI is off, `NrwCoordinator` uses its regex parser instead.
  5. **The ORR PDF parser** (`scraping/orr/orr_ai_pdf_parser.ex`).

  Each sends regulator text (public PDFs or news articles) to the model, and that text names defendants: sole traders, directors and individuals. So it's personal data (the brief says so too), even though it's public.
- **Prod's provider:**
  - `config/runtime.exs:212`: prod reads `AI_ENRICHMENT_PROVIDER` with no default, and unset or blank gives `Client.Disabled`, which answers `{:error, :ai_disabled}`.
  - Stack's compose passes it as `${SERTANTAI_ENFORCEMENT_AI_ENRICHMENT_PROVIDER:-}`, so it's blank unless set (`docker/docker-compose.yml:276`).
  - Stack's `subprocessors.md:43` says no OpenAI key is set in prod (checked by name, 2026-12-06).
  - Not yet confirmed: the live value in the admin container. That's a read on prod, so it needs your go.
- **Dev and the past:** the RunPod model evaluations (`docs-dev/ai/runpod-*.md`) and the parsers' default comments (`provider: :runpod`) show that RunPod was used from your PC for parser development. The annex records that as past development processing, from what the docs show, without claiming more.

## Approach

1. **Confirm prod (your go, read-only):** whether `AI_ENRICHMENT_PROVIDER`, `RUNPOD_API_KEY` and `OPENAI_API_KEY` are set in the admin and tenant containers, by **name and empty or not** only, never a value. Plus a count of prod `workbench.enrichments`. Expected: all blank, and 0. If not, it's the stop.
2. **Write `docs/ai-processing.md`** from the template, Status `draft`:
   - the features table: all five, personal data **yes**, status **off in prod** (enrichment: **not wired**);
   - **one section per feature**, filled from the code: the data sent (the exact text and fields per parser; for enrichment, the case or notice fields its prompt uses, from `enrichment_service.ex` and `docs-dev/ai/prompts.md`), the models, the provider options, the roles (Spongl as controller: public data, no tenant data; policy §3, R2), automated decisions (none: the output is a parsed record or a summary; the parsers' records feed releases that a person approves), and the halt rule (set the provider blank);
   - the fields the template needs and we can't fill (the commitments, the TRA, the subprocessor row, the DPIA pack, the lawful basis): written as **"to do before switching on"**, never invented;
   - open questions for you and the solicitor: the lawful basis for Spongl as controller; whether the parsers count as "AI features" under the policy's §1 (they extract and don't decide); RunPod's region and terms; whether to retire the unwired enrichment code.
3. **A guard, small and in code:** a test that pins the prod default, so that `runtime.exs` with the provider unset gives `Client.Disabled`. If `provider_module/1` with nil or "" isn't already tested, add that test (`test/ehs_enforcement/ai/client_test.exs`). It protects "off until signed off".
4. **Docs:**
   - `docs-dev/ai/README.md` gets a line pointing at the annex and the rule;
   - CLAUDE.md's AI section gets one line: the five features, and that none goes on without its annex section and your sign-off;
   - `docs/README.md` doesn't exist yet (#59, the docs standard). The annex goes in, and #59 indexes it.
5. **Changelog:** for operators, "AI processing annex: all AI features off in prod; nothing to switch on without sign-off".
6. **On your go, follow-ups:**
   - a #68 comment and close;
   - a hub note for its "Adopted by" table (annex: draft, 5 features, all off);
   - stack#32 may want the RunPod row, but only when a feature is to go on, so no new stack issue unless you want one.

## Scope

- **In:**
  - `docs/ai-processing.md` (new);
  - `docs-dev/ai/README.md`;
  - CLAUDE.md;
  - CHANGELOG;
  - possibly `test/ehs_enforcement/ai/client_test.exs` (the off-by-default test).
- **Out:**
  - switching any feature on;
  - the notice (`ai-notice.md`; it's needed only with a feature that's on);
  - removing the enrichment code (an open question);
  - the TRA, the DPA and the subprocessor rows (stack and the hub);
  - the `docs/README.md` index (#59).
- **Image role:** admin (the scrapers and Oban); the tenant has no AI path. No code behaviour changes.
- **Cross-service:**
  - stack's `subprocessors.md`: no change while all is off;
  - the hub's `devkit/ai/README.md` "Adopted by": a note.

## Pass rule

1. Prod read: the AI provider is blank (or `none`) in both containers, and no AI key is set; `workbench.enrichments` is 0. Or, if not, the stop.
2. `docs/ai-processing.md` follows the template's headings and fields, has all five features, marks each one's personal data and status, and invents no commitment, TRA or sign-off ("to do" where unknown).
3. Every data field it names is checked against the code (the prompt builders in the five modules).
4. A test shows a blank or unset provider gives `Client.Disabled`.
5. The profile's backend checks pass (format, compile, credo, tests in both roles) if a test is added; otherwise the light check on commit.

**The stop:** prod has a provider or a key set (personal data may have been sent: I report it and wait); the template asks for a decision that only you or the solicitor can make, and leaving it "to do" would mislead; the time box reaches its halfway point.

## Todos

- Review: prod read of the AI env names and the enrichments count (Jason's go)
- Build: `docs/ai-processing.md`, the features table and the five sections, from the code
- Build: the off-by-default client test (if missing)
- Build: `docs-dev/ai/README.md`, CLAUDE.md line, CHANGELOG
- Verify: fields checked against the prompt builders; checks pass
- Close: `/sertantai:session-close`; on Jason's go, the #68 comment and close and the hub note

## Agents

None planned (`sertantai:summariser` if any output is long).

## Runs that write

- Commits by path.
- **Your go:**
  - the prod read (ssh, read-only, names only);
  - the push;
  - the #68 comment and close;
  - the hub message.
- No DB writes.

## Time box

1.5 hours.

## Verification

- The prod read's output (names and blank or not), recorded in the session doc;
- `mix test test/ehs_enforcement/ai/`;
- a read through the annex against the template;
- the full checks if code changed.
