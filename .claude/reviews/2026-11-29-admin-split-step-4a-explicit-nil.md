# Review: step 4a addendum, the explicit-nil actor

- **Target:** `~/.claude/plans/greedy-wobbling-yao-addendum-explicit-nil.md`, against `.claude/review-standards/plan.md`
- **Reviewer:** `plan-reviewer` (Fable), 2026-11-29, at Jason's request
- **Saved by:** the main session (the reviewer is read-only)

## Findings

### 1. The 64-site count is a regex count, not a site list — Blocker
- **Where:** Facts, "The size of the pattern"; Option A.
- **Finding:** the count reproduces (64 matches, 32 files), but "with no check for nil" is wrong for about half of them:
  - 20 are already guarded with `if actor, do: [actor: actor], else: []`: `tiered_matcher.ex` (6), `unified_case_processor.ex` (3), `enforcement.ex:811` (1), `ea/case_processor.ex` (6), `hse/case_processor.ex` (4);
  - 5 use `actor()`, always a system actor (`backfill_breach_data.ex`);
  - 3 in `metrics.ex` use `system("metrics:refresh")`;
  - 9 are param-map entries, not Ash calls (`agencies/*.ex`).
- That leaves about 25 Ash calls in about 19 files.
- **Missed by the regex:**
  - `scraping_config.ex:207,211` (`actor: context[:actor]`);
  - `hse/notice_scraper.ex:38,63,89`: `rate_limited_request(url)`, with no opts, reaches the same refused read.
- **Fix:** list the sites to change by file and line, and say which are left alone and why.

### 2. Option A leaves the helper and its reach to the builder — Blocker
- **Finding:** "for example `Admin.Actor.opts(actor)`" isn't a decision:
  - the same idiom is already inline at 20 sites;
  - `Admin.Actor` already has `or_system/2` and `put_default/2`;
  - the plan doesn't say whether the inline guards move to the helper, or why a nil actor skips authorisation rather than defaulting to a system actor.
- **Fix:** fix the helper's name, module and spec; say whether the 20 guards are converted; state that nil means "not requested" (D5 b), and that a non-nil, non-admin actor is still passed and refused.

### 3. Option B names the wrong file and overstates its risk — Blocker
- **Finding:** the refused read is in `scraping_config.ex:288`, not in `RateLimiter`.
  - `get_active_config/1` has four callers: `rate_limiter.ex:101`, `scrape_coordinator.ex:68`, `agencies/hse.ex:153` and `agencies/ea.ex:175`.
  - The TieredMatcher risk the plan names is already guarded.
- **Fix:** name the file, the function and the source string; restate B's remaining exposure from the corrected site list.

### 4. No tests named for any option — Major
- **Finding:** the only check is "rerun the scrape". 1,193 tests passed with the bug present, and Finding 8's change from nil to a system actor in the tests hid the pattern.
- **Fix:** name these tests:
  - `get_active_config([])`;
  - the `RateLimiter` config load with no actor;
  - a processor called with a nil actor;
  - the helper's nil and non-nil cases;
  - a hub-shaped actor through the helper is still forbidden.

### 5. Pass rule 6 and the stop rule are asked for, not proposed — Major
- **Finding:** the plan asks Jason what they "become" with no candidate wording.
- **Fix:** propose the wording for each option: which scrapes must pass, and the new file ceiling.

### 6. Runs that write aren't listed — Major
- **Finding:** three writes go unmarked: the scrape rerun (it writes to the dev DB), the `failed` session `9161f1cb…`, and C's "commit what's green".
- **Fix:** list each one with what it writes.

### 7. Option C isn't a plan — Major
- **Finding:** C has no scope. The parent plan sizes 4c at 74 lib files and 46 test files.
- **Fix:** state what is committed, what state the admin image is left in, and what the re-plan covers.

### 8. Line cite — Nit
- **Finding:** `Keyword.has_key?(opts, :actor)` is at `helpers.ex:391`, not 390.

## View on A, B and C

- **A, narrowed, is the pick.**
  - It is what D5 (b) already says, and it extends the idiom already used at 20 sites.
  - It weakens nothing that's tested:
    - the tenant image is `:by_default`;
    - HTTP is gated by `RequireAdminActor`;
    - a non-nil foreign actor is still refused.
  - It needs no undoing in 4c, because `[]` under `:by_default` is refused just as `actor: nil` is.
  - The real size is about 25 sites, but that's still past the 40-file stop, so the stop rule needs restating.
- **B** fixes one symptom by a different rule, and leaves the next unguarded site to be found by the next dev scrape. It's acceptable only if `get_active_config/1` itself is fixed and the rest are listed as known failures.
- **C** isn't justified: todos 1–6 are green, and the fault is one idiom, not the design.
