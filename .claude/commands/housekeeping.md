End-of-work housekeeping: find what's stale, unpushed, open or eating disk, then clear it with Jason's go. **Read-only until Jason picks.** Run it after closing a session (`/sertantai:session-close`), or whenever Jason asks "anything to tidy?".

Scope: this repo (`sertantai-enforcement`) and what enforcement owns on this machine. The stack repo (`~/Desktop/sertantai-stack`, nginx), other repos (hub, auth, legal, SIF) and their sessions' artefacts are **reported, never touched**. Tell those sessions instead.

## 1. Scan (read-only)

Run these and collect the results into one table (item, size or count, owner, suggestion):

1. **Sessions:** `grep -l '^status: \(active\|pending\|suspended\)' .claude/sessions/*.md` (ignore README.md).
   - An `active` session that's finished needs `/sertantai:session-close`.
   - A `pending` stub that's obsolete is closed with a reason.
   - Uncommitted session-doc edits need committing.
2. **Git, for `sertantai-enforcement`:** `git status --short` (ignore Jason's own untracked files) and `git log --oneline origin/main..HEAD`. Also the CI result for HEAD: `gh run list --branch main --limit 1`.
3. **GitHub issues:** `gh issue list --state open`. For each one, check whether recent work did it (search commits and session docs for `#N`). Mark each as done (close with a comment linking the commits), partly done (comment), still open, or a feature (leave).
4. **Docker**, with `docker system df` first:
   - dangling images and volumes (`docker images -qf dangling=true`, `docker volume ls -qf dangling=true`);
   - enforcement's own images not used by any container (`docker ps -a --filter ancestor=<img>`), i.e. old `sertantai-enforcement*` tags. Keep the tag the dev containers and prod run;
   - reclaimable build cache.
   - **Never** a named volume, above all `sertantai-enforcement_postgres_data` (the only dev data; CLAUDE.md). Never another project's image without asking its session.
5. **Files:**
   - `~/backups/` (env backups hold secrets: delete when superseded; DB dumps: keep while a rollback might need them);
   - `/tmp/sert-enf-*.log` and other dev-script logs;
   - this session's scratchpad;
   - `frontend/test-results`, `frontend/playwright-report` and stray `frontend/build`;
   - any `.env.bak*` left inside a repo (risk of a secrets commit).
6. **Running processes:** enforcement left running from source on :4002/:5174 (`ss -ltnp`), `mix phx.server`/`vite` processes from earlier runs, and test containers (e.g. a podman nginx). The dev containers' ports (5434, 3001) are not stale, and :5173/:4006/:4000 belong to the hub and auth.
7. **Prod artefacts** (report only): what `scripts/deployment/` left behind (rollback tags, env backups, dumps). Note their age; deleting them is Jason's call. Prod enforcement may be intentionally down; that isn't an incident.
8. **Cross-session loose ends:** a peer session told it can do something but not yet confirmed; a promise made to a peer ("I'll tell you when…") that's still open.
9. **Git hooks:** `git config core.hooksPath` must print `.githooks`. If not, the hooks (and the shared tenant-name check) are off: run `.githooks/setup.sh`.
10. **Session index:** `scripts/maintenance/session_index.py` must build with `0 warnings`. A warning means a session doc whose frontmatter doesn't parse, and the doc gets fixed.
11. **Memory:** any durable fact learned (a decision, a new rule from Jason) that belongs in auto-memory and isn't there yet.

## 2. Report and ask

Show the table grouped as: **Must** (unpushed commits, uncommitted docs, open sessions, secrets at risk), **Should** (stale images, volumes and files, issues to close), **Report only** (other owners, prod artefacts). Then use **AskUserQuestion** (multi-select) for the actions. Every deletion, push, issue comment or close, and peer message is Jason's go.

## 3. Act on the picks

- Deletions by exact name, never a broad prune except the build cache, and only if picked.
- Commits by path; push only with the go; then watch CI.
- Issue comments say what was done, with the commits; close only with the go.
- Message the peers.
- Update memory.

## 4. Confirm

Re-run the parts of step 1 that changed, then report: what was cleared (with sizes), what's left and why, and the git state (0 unpushed or not).
