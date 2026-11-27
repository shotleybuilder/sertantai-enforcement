# Research: AI in the Client, Not the App (MCP for Sertantai)

**Status:** research, not a decision · **Date:** 2026-11-27 · **Scope:** sertantai-enforcement, with stack-wide implications

**Question:** Should Sertantai let a user's own AI client (Claude, ChatGPT, Copilot and so on) use our apps through MCP, with the apps fully deterministic? If so:

- Should there be one Sertantai MCP server (in the hub), or one per client app?
- What does the pattern change in enforcement?

---

## 1. Summary

1. **The pattern fits enforcement well.** Most of what enforcement holds is public UK regulator data (cases, notices, offenders, offences, legislation, agencies). The useful questions are open-ended: "which waste companies in Wales were prosecuted twice since 2023?", or "compare HSE fines for working-at-height offences by year". Today we answer them with an in-app model translating English into table filters. A frontier model in the user's client is better at that than our Phi3, and the user's subscription pays for the inference.
2. **Recommendation: one MCP server per client app, one authorisation server for the stack, and the hub as the directory.**
   - Each Phoenix app mounts a thin MCP endpoint built from its own Ash actions (`ash_ai`), e.g. `https://enforcement.sertantai.com/mcp`.
   - `sertantai-auth` becomes the single OAuth 2.1 authorisation server for every one of them. This is the work already asked for in sertantai-auth#23.
   - The hub lists the servers and can later front them with a single aggregating "Sertantai" connector, if users want one connection rather than several.
   - Don't start with a hub-hosted MCP that knows every service's tools. It couples the hub to every app's schema, and the hub is the busiest repo.
3. **What it removes from enforcement:**
   - the NL Query service: `NLQueryController`, Ollama/Phi3 on RunPod, its prompts and model-evaluation work, and the frontend `NaturalLanguageQuery` component;
   - the open question of which model to host.

   The app becomes scrapers, clean data, typed and documented read actions, and a UI.
4. **What blocks it before any MCP work:**
   - The enforcement JSON API's write and admin routes are unauthenticated, and the resources have no Ash policies (§7.1).
   - The stack has no credential except a user login JWT (auth#23).
5. **Start small:** read-only tools over public data, on enforcement alone, possibly without auth at first (§6, phase 1). This is the one place in the stack where an unauthenticated MCP endpoint is defensible.

---

## 2. The pattern

| | AI in the app (today) | AI in the client (proposed) |
|---|---|---|
| Who runs the model | We do (Ollama/Phi3, RunPod) | The user's AI client |
| Who pays for inference | Sertantai | The user's subscription |
| What the app exposes | A text box, plus a translation endpoint | Typed tools: search, get and aggregate |
| Model quality | What we can afford to host | Frontier models, improving without our work |
| Determinism | Model output decides the query | The app is deterministic; the client decides what to call and how to present it |
| Testing | Model evaluation, prompt regressions | Ordinary ExUnit tests of Ash actions |
| Cross-app questions | Impossible: each app's AI sees one app | The client composes across every server the user has connected |

The last row matters most for Sertantai. A compliance user's real questions span apps, for example: "for the laws in my register (compliance), what enforcement has there been against similar companies (enforcement), and what do the regulations require (legal)?" With per-app AI, no app can answer that. With MCP, the user's client asks each server and joins the results itself.

## 3. Where MCP stands (spec 2026-07-28)

These are the facts that decide the design. Sources are in §10.

- **Transport is stateless Streamable HTTP.** Protocol-level sessions (`Mcp-Session-Id`) and the `initialize` handshake are gone. Each request carries its protocol version and the client's capabilities, and servers implement `server/discover`.
  - A stateless MCP endpoint can sit behind nginx like any other JSON API: no sticky sessions, and scaling is trivial.
  - State across calls (e.g. pagination) uses handles that the server mints and the client passes back as tool arguments.
- **Authorisation is optional.** When it's used:
  - the MCP server is an **OAuth 2.1 resource server** and MUST publish Protected Resource Metadata (RFC 9728);
  - clients send a `resource` indicator (RFC 8707);
  - servers MUST reject tokens not issued for them as audience;
  - servers **MUST NOT accept or transit other tokens**. A gateway can't forward a user's token to backends; it has to obtain its own (token exchange).
- **Client registration:**
  - Client ID Metadata Documents are now the recommended mechanism.
  - Dynamic Client Registration is deprecated but still allowed.
  - Credentials are keyed by issuer.
  - With one issuer (sertantai-auth) for every Sertantai server, a client registers once and sign-in is single sign-on across them.
- **Tasks** (long-running work) moved to an extension. Sampling, roots and logging are deprecated. None of this is needed for read-only data tools.
- **Tool results** may carry `structuredContent` that matches a declared `outputSchema`. This is the right shape for case and notice records, so clients get data rather than prose.

**ash_ai (v1.5.x)** is the Ash-native way to build the server:

- **Tools** are declared on the domain (`tools do tool :search_cases, Case, :search end`) and mounted with `forward "/mcp", AshAi.Mcp.Router, tools: [...]`.
- **Protocol versions:** it supports 2026-07-28, 2025-11-25, 2025-06-18 and 2025-03-26 on one endpoint.
- **Resources** are supported, through an `mcp_resources` DSL.
- **Auth** is a plug in an `:mcp` pipeline that sets the Ash **actor**. Tool calls therefore go through the same actions and policies as the UI.
- **It is not an authorisation server.** Its README points to `ash_authentication_oauth2_server` for that role.
- The `description`s on actions and arguments become the tool documentation. Compliance already writes them for AI clients (sertantai-compliance `CLAUDE.md`).

## 4. One Sertantai MCP, or one per app?

### Options

**A. One hub MCP (an aggregator or gateway).** Users add one "Sertantai" connector, and the hub calls each service.

- **For:**
  - One connection, one consent screen, one place for audit and rate limits.
  - The hub is already the API gateway for `sertantai.com/api/*` (sertantai-stack `docs/ROUTING_ARCHITECTURE.md`).
- **Against:**
  - The hub must know every service's tools and schemas, and change whenever any of them changes.
  - The spec forbids token passthrough, so the hub needs per-service credentials or token exchange.
  - A hub outage takes out every app's MCP.
  - The hub is the most contended repo, and it's busy now.

**B. One MCP per app.** Each Phoenix app serves `/mcp` from its own Ash domain.

- **For:**
  - Each team (session) owns its tools beside its data and actions, so they change together.
  - Tools are Ash actions, so policies and actors are the same code paths as the UI.
  - Failures stay isolated.
  - It needs no new service.
  - Compliance's plan is already this shape (ash_ai over its own actions; sertantai-compliance v0.2 phase C).
- **Against:**
  - The user adds several connectors.
  - Auth must be consistent across apps, or users get several different sign-ins.
  - Cross-cutting rate limiting and audit are per app.

**C. Hybrid (recommended).** B for the servers. One authorisation server (sertantai-auth) for all of them. The hub publishes the directory, and later, only if users ask, an aggregating connector.

- The "against" points for B mostly go away when every server trusts one issuer. The client registers once, the user signs in once, and each server gets its own audience-bound token silently.
- The hub's job is discovery. Its UI can list each app's MCP URL with copy-and-paste instructions for Claude, ChatGPT and others. That's a small hub change, not a platform.
- An aggregator can be added later without touching the apps, provided they stay thin and standard. It would present `enforcement_*`, `legal_*` and `compliance_*` tools, and exchange the user's hub token for service tokens. The industry trend is the same: thin per-service servers first, then a gateway in front if the number of clients or the audit needs justify it.

### Decision criteria

| Criterion | A (hub) | B (per app) | C (hybrid) |
|---|---|---|---|
| Time to first working server | slow (hub, plus every app) | fast (one app) | fast |
| Coupling | high | low | low |
| User setup | 1 connector | N connectors | N now, 1 later (optional) |
| Sign-ins | 1 | N without shared auth | 1 (shared issuer) |
| Spec fit (audience binding, no passthrough) | needs token exchange | natural | natural |
| Fits existing plans (compliance phase C, auth#23) | partly | yes | yes |

## 5. How the pattern simplifies enforcement

### 5.1 What goes away

| Today | After |
|---|---|
| `NLQueryController` (262 lines): English → TableKit filters | Deleted. The client builds tool calls from the tool schemas |
| Ollama/Phi3 on RunPod, `OLLAMA_URL`, pod lifecycle and cost | Gone |
| `docs-dev/ai/nl-query.md`, `prompts.md` (the NL parts), `model-evaluation.md`, the RunPod model guides | Archive. Tool `description`s replace prompt engineering |
| Frontend `NaturalLanguageQuery`, home-page example queries (which call `http://localhost:4002`, broken in prod) | The home page explains the data and links to "use with your AI client" |
| Choosing, benchmarking and upgrading models | Not our problem; clients improve on their own |

The UI keeps its deterministic filters (TableKit). Users without an AI client lose nothing they rely on.

### 5.2 What stays, and becomes the product

- **Scrapers and data quality.** Sixteen agencies: HSE, EA, SEPA, NRW, ONR, OPSS, ORR, MCA, CAA and others. This is the moat. An AI client is only as good as the data behind the tools.
- **Typed read actions with good descriptions.** This is new work: `Case` today has mostly scraping and `create` actions, and only one general read (`:by_date_range`).
- **Enrichment** (`AI.EnrichmentService`, 451 lines). It's a different kind of AI: it *produces* stored data in batch, rather than answering a user. The client pattern doesn't replace it. Options:
  1. keep it as a deterministic-output batch job;
  2. replace it with rules where possible;
  3. run it as a scheduled agent (e.g. Claude Code on a cron) that uses enforcement's own *write* tools under a service token, with human review. `offender_match_reviews` is the obvious candidate.

  Option 3 is the same "AI outside, app deterministic" idea applied to curation. It's later work, after auth exists.

### 5.3 Proposed first tool set (read-only)

| Tool | Backed by (new Ash read action) | Notes |
|---|---|---|
| `search_cases` | `Case :search` | Filters: agency, date range, min/max fine, offender name, legislation, region, outcome. Sort, `limit` ≤ 100, cursor |
| `get_case` | `Case :read` by id or regulator ref | Includes offences, offender, agency, source URL and Sertantai URL |
| `search_notices` / `get_notice` | `Notice :search` / `:read` | Notice type, compliance date, agency |
| `search_offenders` / `get_offender` | `Offender :search` / `:read` | With case and notice history, so a client can answer "repeat offenders" |
| `search_legislation` | `Legislation :search` | Joins to legal later, via the shared legislation identifiers |
| `enforcement_stats` | a generic action | Group by agency, year, legislation or region; sums and counts. The client should never page 41k notices to count them |
| `list_agencies` | `Agency :read` | Coverage and date ranges per agency |

MCP **resources**:

- a data dictionary (field meanings);
- per-agency coverage notes ("NRW from news articles, weekly"; "CAA from monthly PDFs");
- the licence and attribution text. The client should cite UK regulator sources correctly.

Tool design rules:

- Read-only first.
- Bounded page sizes with cursors.
- `outputSchema` plus `structuredContent`.
- Every record carries its canonical `https://enforcement.sertantai.com/...` URL and the regulator's source URL. The crawlable public pages from today's work are those URLs.
- No scraping, admin or match-review tools until auth and policies exist.

## 6. Phased plan

| Phase | Work | Depends on |
|---|---|---|
| **0. Prerequisites** | Lock down the JSON API (§7.1). Add Ash policies to the enforcement resources. Check ash_ai's Ash requirement against our Ash 3.7.6, and upgrade if needed | none |
| **1. Public read-only MCP** | The `:search` actions and descriptions (§5.3) with ExUnit tests. `ash_ai` router at `/mcp`. Rate limiting per IP (Hammer is already a dep). Anonymous at first, because the data is public. Test with MCP Inspector, Claude Code and Claude Desktop. nginx needs a `location /mcp` on enforcement (a stack change) | 0 |
| **2. Stack auth for MCP** | sertantai-auth as the OAuth 2.1 AS: metadata, PKCE, CIMD, `resource` audience per service. Each app publishes RFC 9728 metadata. Authenticated users get higher limits or org features. Shared with compliance's phase C | auth#23, auth#20 |
| **3. Retire in-app NL** | Remove NLQuery, Ollama and the RunPod NL config. Update `docs-dev/ai/` | 1 shipped and used |
| **4. Hub directory, then an optional aggregator** | The hub lists MCP URLs and setup guides. An aggregator only if users want one connector | 2 |
| **5. Agent curation (optional)** | Write tools under service tokens. A scheduled agent for match reviews and enrichment, with human approval | 2 |

Phase 1 needs no other repo except one nginx location, and needs no auth decision. It's the cheapest way to learn whether the pattern earns its place.

## 7. Risks and gaps

### 7.1 The enforcement API is open (fix first)

- **Routes:** the `:api` pipeline (`router.ex`) only *loads* a bearer token if one is present. Routes in it include `PATCH /api/cases/:id`, `PATCH /api/notices/:id`, `DELETE /api/agencies/:id`, `POST /api/scraping/start`, `DELETE /api/duplicates` and the match-review approve/flag routes.
- **Policies:** `Case` has no `policies` block. Only `User` does. So `Ash.update(case, params, actor: nil)` succeeds.
- **Risk:** anyone who can reach the API can edit records or start scrapes. Prod is down today, so this isn't live, but it has to be fixed before prod returns and before any MCP endpoint.
- **Why it matters for MCP:** ash_ai runs tools as an actor through the same actions, so policies are the MCP's security model too.

### 7.2 Other risks

- **Prompt injection through data.** Scraped text (case descriptions, news articles) reaches the user's model. Read-only tools keep the blast radius small. Never return text that pretends to be instructions as anything but data, and keep write tools behind auth and confirmation.
- **Cost and abuse.** An anonymous endpoint over 41k notices invites bulk extraction. Use bounded pages, rate limits, the `stats` tool (so clients don't page through everything) and licence terms in a resource.
- **Accuracy is ours.** A client confidently summarising wrong data is our failure, not the model's. Data quality and coverage notes become more important, not less.
- **Ecosystem churn.** The spec changed a lot in 2026-07-28 (stateless transport, the DCR deprecation). Keep the servers thin and library-backed (ash_ai tracks the spec) so revisions are dependency bumps.
- **Fewer users see the UI.** That's acceptable if the canonical URLs bring them back for detail.

## 8. Relation to existing work

- **sertantai-compliance v0.2:**
  - The phase C "MCP server (ash_ai)" is the same design, and the same blocker (auth#23).
  - Compliance session 02 has the todo "decide the MCP transport and auth approach against auth#23".
  - That decision should be made **once for the stack**, e.g. in `sertantai-stack/docs/`, not separately per app.
- **sertantai-auth #23** (API tokens for agents and services) and **#20** (service-scoped capabilities). #23's open question, "bearer token or the MCP OAuth flow?", is answered by the spec: for user-facing clients like Claude or ChatGPT, OAuth with audience-bound tokens. API tokens still matter for scripts and scheduled agents (phase 5).
- **The crawlable public site** (session 2026-11-27): the public pages serve people and crawlers, and MCP serves agents. Both need stable, canonical URLs per record.

## 9. Questions for Jason

1. Is anonymous, read-only MCP over public enforcement data acceptable for phase 1, or must every call be tied to a Sertantai account (for commercial or licensing reasons)?
2. Should the stack-wide MCP auth decision live in sertantai-stack docs, with compliance and enforcement both following it?
3. Should NL Query be retired once phase 1 works, or kept for users without an AI client?
4. Is the enforcement API lockdown (§7.1) an issue to raise now, separate from MCP?
5. Is "one Sertantai connector" (an aggregator) a product goal, or is a directory of per-app connectors enough?

## 10. Sources

- MCP specification 2026-07-28, changelog: https://github.com/modelcontextprotocol/modelcontextprotocol/blob/main/docs/specification/2026-07-28/changelog.mdx
- MCP authorisation (2026-07-28): https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization
- MCP authorisation tutorial (CIMD over DCR): https://modelcontextprotocol.io/docs/2026-07-28/tutorials/security/authorization
- ash_ai `AshAi.Mcp.Router`: https://hexdocs.pm/ash_ai/AshAi.Mcp.Router.html
- ash_ai `AshAi.Mcp`: https://hexdocs.pm/ash_ai/AshAi.Mcp.html
- Gateway vs per-service patterns (vendor and practitioner views, not consensus):
  - https://arcade.dev/blog/mcp-gateway-pattern
  - https://www.descope.com/blog/post/developer-guide-mcp-gateways
  - https://atlan.com/know/ai-agent/what-is-an-mcp-gateway/
  - https://aaif.io/blog/the-enterprise-mcp-scaling-paradox-why-every-agent-needs-a-tailored-backend
  - https://arxiv.org/pdf/2606.30317
- Internal:
  - sertantai-compliance `.claude/sessions/v0.2/meta.md` (phase C) and `02-api-surface.md`
  - sertantai-auth #23 and #20
  - sertantai-stack `docs/ROUTING_ARCHITECTURE.md`
  - this repo: `lib/ehs_enforcement_web/router.ex`, `lib/ehs_enforcement/enforcement/resources/case.ex`, `docs-dev/ai/`
