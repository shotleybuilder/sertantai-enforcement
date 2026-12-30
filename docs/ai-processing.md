# Enforcement: AI processing annex

*Template from `sertantai-hub/devkit/ai/templates/ai-annex.md`. This is enforcement's copy, filled in (#68). It goes in `docs/README.md` (kind: reference) once that index exists (#59). Not legal advice; for the solicitor.*

**Status:** draft · **Last checked:** 2026-12-30 · **Policy:** `sertantai-hub/devkit/ai/policy.md` v0.1

This annex lists every AI feature in enforcement, as `policy.md` §1 defines them, under the policy's rules. A feature isn't switched on until its section here is complete and Jason has signed it off.

## How AI is switched on

All five features call one client, `EhsEnforcement.AI.Client.get_client/0`, and one setting chooses its provider: `AI_ENRICHMENT_PROVIDER`. The choices are `runpod`, `openai`, `ollama`, `mock` or `none`.

- **In prod**, `config/runtime.exs` reads the setting with no default, and stack's compose passes it blank unless it is set (`SERTANTAI_ENFORCEMENT_AI_ENRICHMENT_PROVIDER`). An unset or blank setting, or `none`, gives `AI.Client.Disabled`. That client sends nothing and answers `{:error, :ai_disabled}`. `test/ehs_enforcement/ai/client_test.exs` pins this. **Read on 2026-12-30:** in both prod containers (admin and tenant), `AI_ENRICHMENT_PROVIDER`, `RUNPOD_API_KEY`, `RUNPOD_ENDPOINT` and `OPENAI_API_KEY` are all blank (checked by name, not value), and there are 0 enrichments (`workbench` and `public`). So prod has sent nothing to an AI provider.
- **The halt rule for every feature:** set the provider blank or `none`, and restart the admin container.
- **The tenant image** has no AI path. Every feature runs in the admin image, over the working copy.
- **No tenant's data is involved.** Every input is public regulator material, or records built from it. That is why the tenant's `ai` claim and its gate (`docs/ai-authorisation.md` §4) don't apply. Spongl Ltd decides these purposes itself, so it is likely the controller (policy §3, research R2).

## Features

| # | Feature | Personal data? | Status |
|---|---|---|---|
| 1 | Enrichment: summaries, tags and links for cases and notices | yes | off: no caller in the code; AI off in prod |
| 2 | CAA prosecutions PDF parser | yes | off in prod (AI off); used by hand for the legacy PDFs |
| 3 | MCA prosecutions PDF parser (2010–2019) | yes | off in prod (AI off); used by hand |
| 4 | NRW news article parser | yes | off in prod: the weekly NRW scrape uses its regex parser while AI is off |
| 5 | ORR prosecutions PDF parser | yes | off: no caller in the code; AI off in prod |

**Personal data:** regulator texts name defendants, and some of them are people: sole traders, partners, directors, and individuals prosecuted in their own name. The data is public, but it is still personal data, and convictions are criminal offence data (UK GDPR Art. 10). That is an open question below.

**Past development processing:** the parsers were built and tested against RunPod-served open models from the developer's machine (`docs-dev/ai/runpod-*.md`, `model-evaluation.md`). Those runs sent the same public regulator text. What was sent, and when, is recorded only in those docs.

## Feature 1: Enrichment

| Field | Value |
|---|---|
| **What it does** | Writes a plain-English and a professional summary of a case or notice, and suggests tags, regulation links and a repeat-offender flag |
| **Who uses it, and the human step** | Admin only. There is no caller, route or UI today: `AI.EnrichmentService.enrich_case/2` and `enrich_notice/2` exist, but nothing calls them. A use would need an admin review step before a release publishes the result |
| **Purpose (per phase)** | Explaining published records to readers. No training |
| **Roles** | Spongl controller (public data; no tenant data); the provider would be Spongl's processor *(policy §3)* |
| **Data sent or used** | Case: the offender's name, case reference, action type, action and hearing dates, result, fine, costs and breaches text. Notice: the offender's name, the notice reference, type, notice, operative and compliance dates, the notice body, the breaches or requirements, and the legal act and section (`build_case_enrichment_messages/1`, `build_notice_enrichment_messages/1`). **Never:** a tenant's data, or users' accounts or sessions *(policy §7)* |
| **Special category data** | None expected. Criminal offence data (convictions) is in the case text: open question 1 *(policy §8)* |
| **Redaction** | None. The offender's name is sent. To do before switching on: decide whether to send the name at all *(policy §7)* |
| **Provider and models** | Not chosen. The code supports RunPod (an OpenAI-compatible serverless endpoint), OpenAI (`OPENAI_MODEL`, default `gpt-4-turbo`) or Ollama |
| **Provider's commitments** | To do before switching on *(policy §5)* |
| **Where it's processed; transfer** | To do before switching on: depends on the provider; a TRA is needed if it is outside the UK *(policy §6)* |
| **Sub-processor list** | No row yet. Stack's `subprocessors.md` has an OpenAI row that says nothing is sent while no key is set. To do before switching on |
| **Gate** | Not the tenant `ai` claim (no tenant data). The gate is the provider setting, plus Jason's sign-off |
| **Audit** | The result is stored as an `Enrichment` record with `model_version` and `generated_at`. To do: a decision record *(policy §9)* |
| **Automated decisions (Art. 22A–22C)** | None: the summary describes a public record and makes no decision about the person *(policy §9)* |
| **Scope limit** | Not to be used to judge, score or rank a person or company beyond what the record says *(policy §9)* |
| **Human review evidence** | To do, with the review step |
| **Accuracy** (own models) | Not our own model |
| **Retention** | Inputs: not kept beyond the call. Outputs: as long as the record. The provider's retention: to do |
| **Rights** | An enrichment belongs to its case or notice, but it isn't archived with it: today the HSE loader keeps a withdrawn record that has an enrichment, with a warning. To do before switching on: how correction and erasure reach the enrichment, and the provider's side |
| **DPIA support pack** | To write |
| **Halt rule** | The provider blank or `none` (above) |
| **Open questions** | 1, 2, 4 |

## Feature 2: CAA prosecutions PDF parser

| Field | Value |
|---|---|
| **What it does** | Reads the text of a Civil Aviation Authority prosecutions PDF and lists each defendant with the offence and penalty |
| **Who uses it, and the human step** | Admin, by hand, for the legacy-format PDFs (`CaaProsecutionScraper`, `Agencies.Caa`). The records go into the working copy. A person reviews and approves each release before anything is published |
| **Purpose (per phase)** | Extracting public records into the database. No training |
| **Roles** | Spongl controller; the provider would be Spongl's processor *(policy §3)* |
| **Data sent or used** | The PDF's full extracted text and the fiscal year (`caa_ai_pdf_parser.ex`, the user message). **Never:** anything but the regulator's published PDF |
| **Special category data** | None expected; criminal offence data, as for Feature 1 |
| **Redaction** | None: the names are what's being extracted |
| **Provider and models** | As for Feature 1. Developed against RunPod |
| **Provider's commitments** | To do before switching on |
| **Where it's processed; transfer** | To do before switching on |
| **Sub-processor list** | To do before switching on |
| **Gate** | The provider setting, plus Jason's sign-off. With AI off, the AI path returns an error and nothing is sent |
| **Audit** | Each run is a scrape session (`ScrapeSession`) with its counts |
| **Automated decisions (Art. 22A–22C)** | None: it copies what the regulator published |
| **Scope limit** | Extraction only. The record is the regulator's |
| **Human review evidence** | The release approval (`/admin/releases`) |
| **Accuracy** (own models) | Not our own model. The parser's JSON handling is tested (`caa_ai_pdf_parser_test.exs`, Mock client) |
| **Retention** | Inputs: not kept by us beyond the run. Outputs: the case records |
| **Rights** | As for any case: correction or archiving in the admin |
| **DPIA support pack** | To write |
| **Halt rule** | The provider blank or `none` |
| **Open questions** | 1, 2, 3 |

## Feature 3: MCA prosecutions PDF parser

| Field | Value |
|---|---|
| **What it does** | Reads the text of a Maritime and Coastguard Agency prosecutions PDF (the 2010–2019 yearly PDFs) and lists each case |
| **Who uses it, and the human step** | Admin, by hand (`McaCoordinator.scrape_single_pdf_year/2`, `scrape_pdf_years/1`). The monthly MCA schedule doesn't use it. Release approval as for Feature 2 |
| **Purpose (per phase)** | As for Feature 2 |
| **Roles** | As for Feature 2 |
| **Data sent or used** | The PDF's full extracted text and the year (`mca_ai_pdf_parser.ex`) |
| **Special category data** | As for Feature 2 |
| **Redaction** | None |
| **Provider and models** | As for Feature 1. Developed against RunPod |
| **Provider's commitments** | To do before switching on |
| **Where it's processed; transfer** | To do before switching on |
| **Sub-processor list** | To do before switching on |
| **Gate** | As for Feature 2 |
| **Audit** | The run's log and counts |
| **Automated decisions (Art. 22A–22C)** | None |
| **Scope limit** | Extraction only |
| **Human review evidence** | The release approval |
| **Accuracy** (own models) | Not our own model |
| **Retention** | As for Feature 2 (the PDF is a temp file, deleted after the run) |
| **Rights** | As for Feature 2 |
| **DPIA support pack** | To write |
| **Halt rule** | The provider blank or `none` |
| **Open questions** | 1, 2, 3 |

## Feature 4: NRW news article parser

| Field | Value |
|---|---|
| **What it does** | Reads a Natural Resources Wales news article about a prosecution and extracts the cases it reports |
| **Who uses it, and the human step** | The weekly NRW scrape (`NrwCoordinator`, `Agencies.Nrw`), and admin scrapes. With AI off, the scrape uses the regex parser and sends nothing. Release approval as for Feature 2 |
| **Purpose (per phase)** | As for Feature 2 |
| **Roles** | As for Feature 2 |
| **Data sent or used** | The article's title, URL, publication date and body text (`nrw_ai_article_parser.ex`) |
| **Special category data** | As for Feature 2 |
| **Redaction** | None |
| **Provider and models** | As for Feature 1. Developed against RunPod |
| **Provider's commitments** | To do before switching on |
| **Where it's processed; transfer** | To do before switching on |
| **Sub-processor list** | To do before switching on |
| **Gate** | The provider setting (`AI.Client.enabled?/0` chooses AI or regex), plus Jason's sign-off |
| **Audit** | The scrape session, and the scheduled-jobs line (`enforcement.nrw`) |
| **Automated decisions (Art. 22A–22C)** | None |
| **Scope limit** | Extraction only |
| **Human review evidence** | The release approval |
| **Accuracy** (own models) | Not our own model; the regex parser is the baseline |
| **Retention** | As for Feature 2 |
| **Rights** | As for Feature 2 |
| **DPIA support pack** | To write |
| **Halt rule** | The provider blank or `none`. The scrape carries on with the regex parser |
| **Open questions** | 1, 2, 3 |

## Feature 5: ORR prosecutions PDF parser

| Field | Value |
|---|---|
| **What it does** | Reads an Office of Rail and Road prosecution PDF and extracts the case |
| **Who uses it, and the human step** | No caller in the code: `OrrAiPdfParser` and `OrrAiCaseProcessor` exist, but neither the ORR schedule nor the admin uses them |
| **Purpose (per phase)** | As for Feature 2 |
| **Roles** | As for Feature 2 |
| **Data sent or used** | The PDF's full extracted text and the year (`orr_ai_pdf_parser.ex`) |
| **Special category data** | As for Feature 2 |
| **Redaction** | None |
| **Provider and models** | As for Feature 1 |
| **Provider's commitments** | To do before switching on |
| **Where it's processed; transfer** | To do before switching on |
| **Sub-processor list** | To do before switching on |
| **Gate** | As for Feature 2 |
| **Audit** | To do, if it's wired |
| **Automated decisions (Art. 22A–22C)** | None |
| **Scope limit** | Extraction only |
| **Human review evidence** | The release approval, if it's wired |
| **Accuracy** (own models) | Not our own model |
| **Retention** | As for Feature 2 |
| **Rights** | As for Feature 2 |
| **DPIA support pack** | To write |
| **Halt rule** | The provider blank or `none` |
| **Open questions** | 2, 4 |

## Open questions (for Jason and the solicitor)

1. **Criminal offence data.** Convictions of named people are criminal offence data (Art. 10, DPA 2018 Sch. 1). What condition covers Spongl's processing, and does an AI step change it?
2. **The lawful basis** for Spongl as controller of public regulator data, and whether the privacy notice covers AI over it.
3. **The parsers under §1.** They send published regulator text, not customer data. The policy's scope ("any processing of personal data … with an AI system") covers them, but its "AI features" definition says customer data. Confirm that they belong here, as this annex assumes.
4. **Retire the unwired code?** Enrichment and the ORR parser have no caller. Removing them would shorten this list. Keeping them means they stay here, marked off.
5. **RunPod:** the region of the endpoint used in development, and its terms (stack#32 has the TRA question).

## Not personal data

| Feature | What it reads | Provider | Why there's no personal data |
|---|---|---|---|
| — | — | — | Every AI feature in enforcement can see a defendant's name |

## Changes

| Date | Change | Who |
|---|---|---|
| 2026-12-29 | First draft: five features, all off in prod (#68) | Jason, with Claude Code |
| 2026-12-30 | Prod read: AI settings blank in both containers, 0 enrichments | Jason, with Claude Code |
