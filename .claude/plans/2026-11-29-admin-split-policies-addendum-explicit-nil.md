# Plan addendum: Step 4a, the explicit-nil actor (stop rule hit)

**Parent plan:** `/var/home/jason/.claude/plans/greedy-wobbling-yao.md` (admin split step 4a: actor and policies; approved 2026-11-29; D5 (b), "staged").
**Session doc:** `/var/home/jason/Desktop/sertantai-enforcement/.claude/sessions/2026-11-29-admin-split-policies.md` (Findings 1–11).
**Repo:** `/var/home/jason/Desktop/sertantai-enforcement`

## What happened

Todos 1–6 are done. Both test roles are green: admin 1,193 passed, tenant 36 passed, 0 failures. In the dev check (pass rule 6), `GET /api/cases/:id` and a no-op `PATCH /api/agencies/:id` returned 200 with the stand-in actor. The 1-page HSE scrape (`POST /api/scraping/start`) returned 201, then the session went to `failed` before page 1:

```
[error] Failed to load configuration: %Ash.Error.Forbidden{... ScrapingConfig.active ... actor: nil ...}
[error] Scraping failed for session ...: %RuntimeError{message: "Unable to load scraping configuration for rate limiting"}
```

## Facts

- The admin image's domains are `authorize :when_requested` (D5 b). Ash 3.7.6 decides this with `Keyword.has_key?(opts, :actor)` (`deps/ash/lib/ash/actions/helpers.ex:390`). So **an explicit `actor: nil` requests authorisation** and the policy refuses it. Only an absent key skips authorisation.
- A soft destroy (ash_archival) always sets the key (`deps/ash/lib/ash/actions/destroy/destroy.ex:24`). See Finding 7, fixed in the offender merge and the test fixtures.
- The call chain that failed:
  - the controller passes the stand-in admin actor to `HseCaseCoordinator.scrape_batch/5`, which defaults a nil actor to `system("scrape:hse")`;
  - but `Hse.CaseScraper` → `Scraping.RateLimiter.rate_limited_request(url, opts)` gets no actor in `opts`;
  - and `ScrapingConfig.get_active_config/1` does `Ash.read(__MODULE__, action: :active, actor: Keyword.get(opts, :actor))` (`lib/ehs_enforcement/configuration/resources/scraping_config.ex:285-288`).
- **The size of the pattern:** 32 lib files have 64 sites that forward `actor: actor`, `actor: opts[:actor]` or `actor: Keyword.get(opts, :actor)` with no check for nil. Controllers are excluded; their actor is always set. They are mostly the scrapers and processors (`scraping/{ea,hse,mca,caa,opss,orr,fra,nrw,sepa}/*`, `scraping/agencies/*`), plus `legislation/tiered_matcher.ex`, `enforcement/unified_case_processor.ex`, `metrics.ex`, `scraping_config.ex`, `case.ex` and `backfill_breach_data.ex`. Any of them breaks whenever the actor isn't threaded down to it.
- **The plan's stop rules** include "the 4a plumbing passes about 40 files". About 45 lib files have already changed (plus tests). Fixing all 32 files exceeds it.
- **4c**, a planned follow-up, threads the real actor through every lib file and flips the admin image to `:by_default`.

## Options

**A. Forward the actor only when it's set.**
- Add a helper, for example `Admin.Actor.opts(actor)`, which returns `[]` for nil and `[actor: actor]` otherwise.
- Apply it at the 64 sites in 32 files, so a call with no actor threaded down stays "authorisation not requested", as D5 (b) intended.
- It's mechanical. Then rerun the scrape. 4c later replaces the helper with real threading and the flip.

**B. Fix the scrape path only.**
- `RateLimiter`'s config read uses a system actor: one file.
- Rerun the scrape, and park the other 31 files for 4c.
- Other deep paths may still fail in dev until 4c: EA, MCA and other agency scrapes, and the TieredMatcher legislation lookup.

**C. Suspend 4a.**
- Commit what's green, suspend the session, and re-plan, for example by bringing 4c forward into this work.

## The decision needed

Which option. If A or B, also: what pass rule 6 and the stop rule become.
