# Plan: Roadmap and versioning (#43)

**Type:** `ops` · **Slug:** `2026-12-24-roadmap-versioning` · **Issue:** #43 (devkit-drift)
**Aim:** give enforcement a roadmap per version line, with v0.4 active ("safe and correct"), so the 37 open issues and 12 open session docs are ordered.

**Version:** `"0.4"`. This session creates the line and is its first row (#43). It's an addition to the roadmap.

## Context

- **#43 (hub, 2026-12-01):** every app keeps `.claude/versions/vX.Y.md` (format: `~/Desktop/sertantai-hub/devkit/versions/README.md`; the hub's `.claude/versions/` is the example). The roadmap is the tracker:
  - every open issue has a row, or a line under "Not this version";
  - delivered rows are marked ✅ with their session and date.
- **Today's drift:** `drift.sh --repo enforcement` shows INDEX PASS (`session_index.py` is already byte-identical to the master) and ROADMAP MISSING.
- **The blocker** (the comment on #43): `.gitignore:141` `.claude/*` also ignores `.claude/versions/`. `git check-ignore -v` confirms it.
- **The backlog to order:**
  - 37 open issues: 15 devkit-drift briefs, 11 bugs, new #65 (auth contract v3), and the old 2025 ideas;
  - drift: VERSIONS BEHIND:11 (phoenix 1.8.17 < 1.8.18 high, ash 3.39.2 < 3.42.1, plug, mint and others), with prod on 0.3.0;
  - GlitchTip: 7 open (HSE raw load `{:ok, nil}`, MCA case creation ×10, `Ash.Error.Unknown` ×6, NRW "Unknown AI provider");
  - 12 non-closed session docs (4 pre-format from 2025, 8 pending or suspended since late November).
- **Jason's choices (2026-12-24):** v0.4's aim is **safe and correct**, and the pruning is **hard**.

## Version lines (from CHANGELOG and the tags)

- `v0.2.md`: **closed**. Releases v0.2.0, v0.2.1, v0.2.2: the admin split, the cutover to prod, dropping Electric. Short Must rows from CHANGELOG, all ✅.
- `v0.3.md`: **released**. v0.3.0 (2026-12-07): the design kit and the Ash advisories round 2. It's in prod and may get a patch.
- `v0.4.md`: **active**, opened 2026-12-24. Aim: prod past every security floor, the data correct, and ready for auth contract v3.

## v0.4 draft order (Jason reorders at the stop below)

**Must**
1. ✅ #43 Roadmap and versioning (this session).
2. Security floors: the 11 BEHIND packages (#54, #55, #58), then a patch release to prod.
3. Scrape data correctness: #41 (HSE re-scrapes never update cases) and #31 (SEPA penalties never saved).
4. The GlitchTip errors:
   - NRW "Unknown AI provider" (a prod env setting?);
   - MCA case creation;
   - the HSE raw load `{:ok, nil}`;
   - `Ash.Error.Unknown`.
   One triage session, with fixes split off if needed.
5. #10 legacy data: check whether the December HSE and legacy sessions finished the migration. If they did, close it (Jason's go); if not, a row to finish it.
6. #65 auth contract v3. It depends on auth publishing v3.

**Should**
- Fleet re-copies with `devkit/sync.sh` (#51, #57, #61, #63; the LIGHT, DEPLOY and ERRORS drift), and CI (#62, #64).
- #56 scheduled-jobs log line (JOBS MISSING).
- #52 layout standard, which takes over the pending `2026-12-07-admin-phone-width`.
- #53 e2e standard, which takes over the pending `2026-11-30-tenant-auth-e2e`.
- #59 docs standard (DOCS DRIFT:9: loose root docs, no `docs/README.md`), then #60 `/help`.
- Bugs: #49, #34, #28, #32, #27, #29, #11.
- Oban 2.24 (the pending session).

**Later:** #9 and #33 (offender matching), #39, #40, the parked progressive offenders, column trimming, #17 MCP server, #6 AI reports, #2 AI enrichment, #5 dynamic user query table, #8 team collaboration. Plus the pending sessions that are still wanted (offender totals, date provenance, the HSE temporary register), each checked in its doc.

**Not this version (closes, Jason's go each):**
- #1 (agency CRUD, local-first) and #7 (Electric sync for saved views): superseded by dropping Electric on 2026-12-04.
- The 4 pre-format 2025 docs (`2025-11-20-Github-Issue-2…`, `2025-12-17-data-completion…`, `2025-12-19-hse-api`, `REPORTING.md`): closed as superseded, with a one-line outcome.
- `2026-11-28-svelte-version-reports` (Svelte 5 is done; #49 remains) and `2026-11-27-crawlable-public-site`: kept or closed after reading each doc.

## Scope

- **In:**
  - `.gitignore` (`!.claude/versions/`);
  - `.claude/versions/v0.2.md`, `v0.3.md`, `v0.4.md`;
  - the frontmatter and status of the stale session docs;
  - this session's doc.
- **Out:** any code, dependency, CI or devkit copy (each is a v0.4 row for its own session), CHANGELOG (`Changelog: none — planning only`), the other repos.
- **Image roles:** none. **Cross-repo:** none. `drift.sh` in the hub is only read.

## Pass rule (fixed)

1. `git check-ignore .claude/versions/v0.4.md` prints nothing, and the 3 roadmap files are committed.
2. `session_index.py --check` passes, and `--versions` lists v0.4 as active with this session.
3. `drift.sh --repo enforcement` (in the hub) shows ROADMAP PASS and INDEX PASS.
4. Every open issue number from `gh issue list --state open` appears in `v0.4.md` (scripted grep: 0 missing).
5. Every pending or suspended session doc is on a row or closed.
6. Jason has approved v0.4's Must order.

**The stop:** after drafting `v0.4.md`, before any commit, show Jason the Must and Should order to reorder. Also stop if a session doc's state is unclear from reading it.

## Todos

- Design: read the 8 pending/suspended docs and #10's state; draft the rows
- Build: un-ignore `.claude/versions/`; write v0.2, v0.3 (from CHANGELOG) and v0.4
- Build: close the superseded session docs; tag the rest with `version:` where they fit a row
- Verify: Jason reorders v0.4 (the stop); pass rules 1–5
- Close: the GitHub closes (#43, #1, #7, #10 if done) on Jason's go; session close

## Agents

None needed. The output is short; the main session reads it.

## Runs that write (each Jason's go)

- The push to GitHub.
- Closing #43, #1 and #7 (and #10 if it's done), with a closing comment each.

## Time box

2 hours.

## Verification

Pass rules 1–5 are commands (`git check-ignore`, `session_index.py --check` and `--versions`, `drift.sh --repo enforcement`, a grep of the issue numbers against `v0.4.md`). Rule 6 is Jason's word at the stop.
