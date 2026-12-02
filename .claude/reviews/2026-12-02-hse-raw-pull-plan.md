# Plan review: HSE raw pull (round 1)

- **Reviewer:** local `reviewer` (Fable 5.2), standards `plan` and `design`.
- **Date:** 2026-12-02.
- **Target:** the plan for session `2026-12-02-hse-raw-pull` (first draft).
- **Saved by:** the main session; the reviewer is read-only.
- **The reviewer's own notes:** it made one read-only `gh issue view 18` call it shouldn't have, and a late search found the HSE VPS review in the session scratchpad, which changed two findings (below).
- **Triage:** in the plan's "Review triage" table; the revised plan is `.claude/plans/hse-raw-pull.md` at close.

### Route alternatives missing — Blocker (design)

- **Where:** Context; §1 "Why Rust".
- **Finding:** The only rejected option is "an Elixir mix task". `.claude/sessions/2026-12-02-hse-from-prod.md` lists three routes (ask HSE, scrape elsewhere and load, egress proxy). `admin-production-split.md` §0 already names "a PC worker" as the fallback. The ranked options and their rejections exist only in the HSE VPS review, which sat in a session `/tmp` directory, so a fresh reader can't rely on them. That review recommends "scrape HSE from the dev machine at home and move the rows to prod"; the plan builds a new raw store instead, and never says why the existing scraper on the PC was rejected.
- **Fix:** Copy the options and reasons into the plan (or commit the review and cite it). Add the reason for a raw store over the existing scraper, and cite the dated decision.

### Id check does not stop escape — Major (plan)

- **Where:** §2 "Ids".
- **Finding:** `^[A-Za-z0-9/._-]+$` accepts `..` and `.`, so "a bad id can't escape the store" is false. "With `/` encoded" doesn't say how.
- **Fix:** State the exact rule and add negative tests.

### Store behaviours left to the builder — Major (plan)

- **Where:** §2, §3.
- **Finding:** These are undecided:
  - whether sha256 is of the raw or gzipped bytes;
  - the version name for two changes in one day;
  - the `state.json` schema and `index.jsonl` `kind` values;
  - how "first seen" is derived;
  - what a "challenge page" is (`api.ex` treats a non-JSON 200 separately);
  - whether a skipped 4xx id is retried every run;
  - exit codes other than 2;
  - the order of new details against re-fetches when the cap hits.
- **Fix:** Decide each in the plan.

### Backfill cursor on a moving list — Major (plan)

- **Where:** §3 `backfill`.
- **Finding:** Results come newest first, 10 a page. A page-number cursor over a multi-day backfill shifts as HSE adds records.
- **Fix:** State the rule, for example re-walk until `totalRows` matches the stored id count.

### Backfill arithmetic and cap — Major (both)

- **Where:** §4; §3 "Politeness".
- **Finding:** The figures have no evidence and don't add up.
  - The plan says "about 40,000 notices", but the fixture's `totalRows` is 30,006.
  - The sum is about 103,000 requests, not 130,000.
  - At the default cap that is 70–90 runs "each with Jason's go".
- **Fix:** Cite live totals, correct the sum, and fix the chunk size and the number of goes.

### Timer claims do not hold on this host — Major (plan)

- **Where:** §4; Pass rule 3.
- **Finding:** `Linger=no`, so a user timer runs only while the user is logged in. `list-timers` doesn't show a disabled timer without `--all`.
- **Fix:** Decide on linger (Jason's go). Make rule 3 checkable: `systemd-analyze verify` plus `list-timers --all`.

### Smoke measure can't fail as written — Major (design)

- **Where:** Pass rule 2.
- **Finding:** A second capped run fetches different details, so "writes no duplicate" is either false or trivially true. "Every request is 200" conflicts with the skip policy for other 4xx.
- **Fix:** Define the second-run check exactly.

### Steps name no files; choices left open — Major (plan)

- **Where:** Todos; §1; §5.
- **Finding:** These are left as builder choices:
  - "`fs2` or `fd-lock`";
  - "`httpmock` or `tiny_http`";
  - the module layout;
  - the edition and toolchain pin;
  - whether `Cargo.lock` is committed.

  A "Design: confirm the endpoints" todo defers what the plan should fix.
- **Fix:** Pick each one and list the files per todo.

### Negative tests thin — Major (plan)

- **Where:** §5.
- **Finding:** These cases are not named: 429, timeout exhaustion, a 200 with HTML or malformed JSON, the lock held, the cap reached mid-id, and a kill between temp file and rename. The fixture source path isn't given.
- **Fix:** Name each case and the fixture source.

### Risks, backing out and the decision record — Major (design)

- **Where:** the whole plan.
- **Finding:** Three parts are missing:
  - **Risks:** none listed. Unstated ones include HSE blocking the home address, which dev scraping also uses, and a new user agent.
  - **Backing out:** nothing covers removing the units or the store.
  - **Decision record:** `admin-production-split.md` isn't in Scope.
- **Fix:** Add Risks and Backing out sections, and put the doc update in Scope.

### Unverifiable evidence — Nit (design)

- **Where:** Context.
- **Finding:** The HSE review exists only in a session `/tmp` directory. It supports the WAF-by-address cause (high confidence) and the `robots.txt` claim. It couldn't tell a single-address block from a range block, so "confirmed" overstates it. Legal's path is `backend/data/cache/clml/`.
- **Fix:** Commit the review under `.claude/reviews/` and cite it; soften "confirmed"; correct the path.

### Open question not listed as one — Nit (design)

- **Where:** §3 "The user agent".
- **Finding:** "No contact address unless Jason gives one" is buried in a bullet.
- **Fix:** Move it to an "Open questions" list, with who decides.
