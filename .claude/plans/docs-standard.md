# Plan: Docs standard (new session `2026-12-30-docs-standard`, #59)

**Type:** `ops` · **Version:** `"0.4"`, the row for #59, the docs standard (`.claude/versions/v0.4.md`)
**Aim:** drift's DOCS column reads PASS for enforcement. The root holds only README, CLAUDE and CHANGELOG, and `docs/README.md` names every entry in `docs/` by kind.

## Context

- **The brief:** #59, from the hub (2026-12-14). The standard is `sertantai-hub/devkit/docs/README.md`, and the index template is `devkit/docs/templates/docs-index.md`. drift shows `DRIFT:9`: 8 loose root docs, and no `docs/README.md`.
- **The 8 root docs:**
  - **Stale bug reports and specs from 2025.** Their subjects are gone: the old HSE scraper (#23), the ElectricSQL sync and the old Docker setup. These are `GITHUB_ISSUE_HSE_NOTICE_PERSISTENCE` (2025-12-02), `GITHUB_ISSUE_HSE_SCRAPING` (2025-11-10), `HSE_PROGRESS_SPEC` (2025-11-10), `SYNC-PERFORMANCE-FIX` (2025-11-22), `MEMORY-MONITORING` (2025-11-22) and `README_DOCKER_SETUP` (2025-07-25).
  - **Still in use:**
    - `PRODUCTION_ENV_CHECKLIST` (last changed 2026-11-29) is a runbook;
    - `README_DATABASE` (correct DB name and port; linked from `README.md:206`) is reference.
- **Links to them:**
  - only `README.md:206` (README_DATABASE), and `SYNC-PERFORMANCE-FIX`, which links to MEMORY-MONITORING (both are archived together);
  - the rest are session docs, which are dated history, so they're left as they are.
- **What's in `docs/` now:**
  - `ai-processing.md` (new, #68);
  - `index.md`, a 2025 index whose links are dead (`installation.md` and `user-guide.md` don't exist);
  - `use-of-template.md`, a 2025 template guide;
  - `running_the_app.md`, iex notes on the removed `Agencies.Hse.Notices`;
  - `admin_guides/`, `user-guides/`.

  Nothing outside session docs links to the three loose files.

## Approach

Use `git mv`, so the history follows each file:
1. **Archive** (`docs/archive/`, frozen): the six stale root docs, plus `docs/index.md`, `docs/use-of-template.md` and `docs/running_the_app.md`. Their names stay as they are, so old session links can still be found.
2. **Runbook:** `PRODUCTION_ENV_CHECKLIST.md` → `docs/runbooks/production-env-checklist.md`.
3. **Reference:** `README_DATABASE.md` → `docs/database-setup.md`. Fix `README.md:206` to point at it.
4. **Write `docs/README.md`** from the template:
   - **Runbooks:** `runbooks/`, and the checklist inside it;
   - **Reference:** `ai-processing.md`, `database-setup.md`, `admin_guides/`, `user-guides/`, and a pointer to `docs-dev/`, where most developer docs live;
   - **Archive:** `archive/`.

   It names every top-level entry, with a trailing slash on each folder. The empty sections are left out. The file says who the docs are for in its first line.
5. **Pointers:**
   - `docs/ai-processing.md`'s note "once that index exists (#59)" becomes a plain statement that the index lists it;
   - one CLAUDE.md line about where docs go;
   - no rewriting of the docs themselves, which is out of scope.

## Scope

- **In:**
  - the 8 root `.md` files, and the three loose `docs/` files (moves only);
  - `docs/README.md` (new);
  - `README.md:206`;
  - `docs/ai-processing.md` (the one note);
  - CLAUDE.md (one line).
- **Out:**
  - editing the moved docs' content;
  - `docs-dev/`, which isn't checked by DOCS and stays as it is;
  - old session docs' links;
  - #60, end-user help.
- **Image role:** none (docs only). The Dockerfiles copy no `.md`. I'll check that.
- **Cross-service:** none. The hub's `fleet.conf` needs no `docs_allow=`.

## Pass rule

1. `~/Desktop/sertantai-hub/devkit/drift.sh --repo enforcement`: DOCS reads PASS.
2. The root has no `.md` but `README.md`, `CLAUDE.md`, `CHANGELOG.md` and `usage-rules.md`, if it's there.
3. No link outside `.claude/sessions/` points at an old path. A grep for the 11 old names outside sessions and the archive finds nothing.
4. The Dockerfiles and scripts don't name a moved file. A grep finds nothing.
5. The light check passes on commit (docs only).

**The stop:** a moved file turns out to be read by a script, a build or another repo; or a doc I meant to archive is still current, in which case I ask.

## Todos

- Build: `git mv` the 9 stale docs to `docs/archive/`, the checklist to `docs/runbooks/`, README_DATABASE to `docs/database-setup.md`
- Build: `docs/README.md` from the template; fix `README.md:206` and the annex note; CLAUDE.md line
- Verify: drift DOCS PASS; the greps for old paths; light check
- Close: `/sertantai:session-close`; on Jason's go, push and the #59 comment and close

## Agents

None.

## Runs that write

- Commits by path.
- **Your go:** the push, and the #59 comment and close.

## Time box

45 minutes.

## Verification

- `drift.sh --repo enforcement` (DOCS);
- `ls *.md`;
- `grep -rn` for each old name outside `.claude/sessions/` and `docs/archive/`.
