---
session: HSE From Prod
type: ops
status: active
opened: 2026-12-02
plan: ~/.claude/plans/greedy-wobbling-yao.md   # approved 2026-12-02 (part 1: the push)
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-preflight, 2026-12-02-hse-raw-pull]
enables: [2026-12-01-admin-split-cutover]
---

# Session: HSE From Prod (ACTIVE)

## Problem

HSE refuses the prod VPS (preflight Finding 4; `.claude/reviews/2026-12-02-hse-vps-review.md`), so `tools/hse-pull` stores HSE's raw JSON on Jason's PC (session `2026-12-02-hse-raw-pull`). Prod's admin app needs the files.

**Aim:** `hse-pull` pushes the store to a restricted folder on the VPS after each successful run, and the stack has a brief to mount that folder read-only into the admin container.

Plan: `~/.claude/plans/greedy-wobbling-yao.md`, approved 2026-12-02.

**Jason's choices (2026-12-02):**
- **This session:** the push (rsync over SSH in two passes, `index.jsonl` last; a key restricted with `rrsync`).
- **Its own session:** the loader (`Scraping.Hse.RawStore`, and the `NoticeProcessor` refactor).

**Carried in:** the catch-up from `hse-raw-pull`, still running.

## Todo

- ⬜ Check: the carried catch-up (§1); Jason decides on the notice details and the timer
- ✅ Build: `hse-pull --push` and `push` (two passes, exit 5), with its tests; fmt and clippy
- ✅ Prepare: the `hse_push` key and alias on the PC; read-only check of the VPS (rrsync, disk) — Jason's go
- ✅ Apply: the VPS folder and the restricted `authorized_keys` line; verify the restriction — Jason's go
- ✅ Apply: the first push, and a second to show it's incremental — Jason's go
- ✅ Docs: the README, the design doc, the stack brief (filed: Jason's go), the loader stub, the 8d stub
- ⬜ Close

## Pass rule (fixed)

1. The catch-up checks are recorded (every register `done`, no skips or blocks, the NAS file count equals the store's), and Jason's two decisions are logged.
2. `cargo fmt --check`, `clippy --all-targets -D warnings` and `cargo test` pass, with every push test the plan names present.
3. **The key is restricted** (Jason's go). With the `hse-push` key:
   - `ssh hse-push true` is refused or does nothing;
   - an rsync aimed outside the folder lands inside it;
   - a read is refused.
4. **The first push** (Jason's go):
   - the remote record-file count equals the local count;
   - the remote `index.jsonl` matches the local one (sha256);
   - a second push transfers 0 files.
5. The stack issue is filed (Jason's go) and linked here and in the 8d stub.
6. The hooks pass, `session_index.py --check` is clean, and `git status` is clean.

**The stop.** Back to Jason if:
- `rrsync` is missing or older than 3.2.4;
- the VPS is short of disk;
- anything on prod beyond the folder and the key would need changing;
- a push fails twice for the same reason;
- it reaches 4 hours.

## Scope

- **In:**
  - `tools/hse-pull/` (`push.rs`, `lib.rs`, tests, README);
  - `admin-production-split.md`;
  - the session docs and a new loader stub;
  - on the VPS: one folder and one `authorized_keys` line;
  - on the PC: `~/.ssh/hse_push` and the alias.
- **Out:**
  - the loader and any Elixir change;
  - the stack's compose (the brief only);
  - deploying the admin image;
  - the note to HSE (it moves to the loader stub);
  - enabling the timer, unless Jason says so.
- **Image role:** none now.
- **Cross-service:** the stack, through a brief: a read-only volume and `HSE_RAW_STORE` on the admin service.

## Runs that write or reach outside (each Jason's go)

- SSH to prod: the read-only check, then the folder and the key line.
- Every push to the VPS.
- Live HSE requests, and enabling the timer.
- Filing the stack issue.
- The push to GitHub.

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|
| 1 | Major | `push` subcommand | A push during a running pull could send an `index.jsonl` whose newest lines name files written after pass 1 | Fixed: `push` takes the store's lock (exit 3 while a run holds it); `--push` runs inside the run's own lock; tested | `0bbbd7a2` |
| 2 | Note | the VPS check (pass rule 3) | rsync 3.2.8, `/usr/bin/rrsync` present, 148 GB free. Folder `~/sertantai-data/enforcement/hse-raw` (755) created; `authorized_keys` backed up (`.bak-hse-push-20261202`), one line added: `restrict,command="/usr/bin/rrsync -wo -no-del <folder>"`. With the key: a shell or command is refused; `..` is refused; an absolute path is anchored inside the folder; a read is refused (write-only); `--delete` is refused by the server; nothing landed outside the folder | PASS; `-no-del` added beyond the plan (the server refuses deletes even if a client asks) | |
| 3 | Note | the first push (pass rule 4) | With the catch-up paused (lock): `hse-pull push` exit 0 in 2.3 s; 760 files local and remote (search pages only; details come after the notice lists); `index.jsonl` sha256 `6ec6b782…` both sides; 3.3 MB. A second push: 0 files transferred (`--stats`), exit 0. Catch-up resumed | PASS | |
| 4 | Note | the stack brief (pass rule 5) | Filed as stack#13: a read-only mount of the VPS folder into `sertantai-enforcement-admin` (and the PC's store into dev `enforcement-admin`), `HSE_RAW_STORE=/data/hse-raw`, nothing for the tenant or nginx, and a backup decision. Linked in the 8d stub | PASS | |
| 5 | Minor | process | The loader stub and the 8d stub were committed with the docs (`ae9bdd58`), not on their own as the profile asks | Noted; later session commits are separate | |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-02 | Explore | Opus 5.5 | Map the HSE scrape pipeline for the loader (in planning) | 65,515 | Cases: `CaseProcessor.process_and_create_case/2` takes no HTTP. Notices: `NoticeProcessor.process_notice/2` re-fetches the details and breaches itself, so it needs a refactor (for the loader session) |
