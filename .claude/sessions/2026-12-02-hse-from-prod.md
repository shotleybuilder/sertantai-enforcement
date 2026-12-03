---
session: HSE From Prod
type: ops
status: closed
closed: 2026-12-03
outcome: success
opened: 2026-12-02
plan: .claude/plans/hse-from-prod.md   # approved 2026-12-02 (part 1: the push); copied from ~/.claude/plans/greedy-wobbling-yao.md
issue: "#18"
topics: [deploy]
depends_on: [2026-12-01-admin-split-preflight, 2026-12-02-hse-raw-pull]
enables: [2026-12-01-admin-split-cutover]
---

# Session: HSE From Prod (CLOSED)

## Problem

HSE refuses the prod VPS (preflight Finding 4; `.claude/reviews/2026-12-02-hse-vps-review.md`), so `tools/hse-pull` stores HSE's raw JSON on Jason's PC (session `2026-12-02-hse-raw-pull`). Prod's admin app needs the files.

**Aim:** `hse-pull` pushes the store to a restricted folder on the VPS after each successful run, and the stack has a brief to mount that folder read-only into the admin container.

Plan: `.claude/plans/hse-from-prod.md`, approved 2026-12-02.

**Jason's choices (2026-12-02):**
- **This session:** the push (rsync over SSH in two passes, `index.jsonl` last; a key restricted with `rrsync`).
- **Its own session:** the loader (`Scraping.Hse.RawStore`, and the `NoticeProcessor` refactor).

**Carried in:** the catch-up from `hse-raw-pull`, still running.

## Todo

- ✅ Check: the carried catch-up (§1); Jason decides on the notice details and the timer
- ✅ Build: `hse-pull --push` and `push` (two passes, exit 5), with its tests; fmt and clippy
- ✅ Prepare: the `hse_push` key and alias on the PC; read-only check of the VPS (rrsync, disk) — Jason's go
- ✅ Apply: the VPS folder and the restricted `authorized_keys` line; verify the restriction — Jason's go
- ✅ Apply: the first push, and a second to show it's incremental — Jason's go
- ✅ Docs: the README, the design doc, the stack brief (filed: Jason's go), the loader stub, the 8d stub
- ✅ Close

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
| 6 | Note | the carried catch-up (pass rule 1) | Finished 2026-12-03 00:21 (exit 0). `cases-current` done (23 pages, 220 cases with details; oldest offence 2004-09-19); `notices` done (887 pages, back to 2024-10-31). 0 HTTP non-200s, 0 skips, 0 blocks across the 7 run logs (the one "no `caseData` list" stop was the past-the-end bug fixed in `eae73d42`). Store 1,571 files and 1,571 index lines, NAS the same; 8.1 MB. Pending: 6,940 notice details (all notices; fewer than the ~10,900 estimated) | PASS (checks); the decisions are Jason's | |
| 7 | Note | Jason's decisions (pass rule 1), 2026-12-03 | (a) A second push, after the catch-up: exit 0 in 2.5 s; 1,571 files both sides; `index.jsonl` sha256 `2f694d44…` both sides. (b) The 6,940 notice details: **let the timer drip them in** (up to 1,500 requests a night, about 10 nights). (c) **The timer is enabled with `--push`**: the unit runs `update --push`; first run Fri 2026-12-04 02:43 | Done | `03c1fea9` |
| 5 | Minor | process | The loader stub and the 8d stub were committed with the docs (`ae9bdd58`), not on their own as the profile asks | Noted; later session commits are separate | |

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
| 2026-12-02 | Explore | Opus 5.5 | Map the HSE scrape pipeline for the loader (in planning) | 65,515 | Cases: `CaseProcessor.process_and_create_case/2` takes no HTTP. Notices: `NoticeProcessor.process_notice/2` re-fetches the details and breaches itself, so it needs a refactor (for the loader session) |

## Outcome

**Success** (2026-12-03). The PC's raw HSE store now reaches the VPS: `hse-pull --push` / `push` (rsync in two passes, `index.jsonl` last, never a delete) to a folder whose key `rrsync -wo -no-del` restricts to writing there. The nightly timer runs `update --push`.

**Pass rule:**
1. PASS: the catch-up checks (Finding 6) and Jason's decisions (Finding 7).
2. PASS: `cargo fmt --check`, `clippy --all-targets -D warnings`, `cargo test` (39: 13 unit, 26 integration), every planned push test present.
3. PASS: the key is restricted (Finding 2).
4. PASS: the first push and the incremental second (Finding 3); the post-catch-up push matches too (Finding 7).
5. PASS: stack#13 filed and linked in the 8d stub (Finding 4).
6. PASS: the hooks pass, `session_index.py --check` is clean, `git status` is clean.

**Findings:** 1 fixed (`0bbbd7a2`); 5 noted (process); the rest are PASS notes.

**State left:**
- the store: 1,571 files, 8.1 MB, with the NAS and the VPS copies matching; 6,940 notice details pending, which the timer fetches;
- the timer: enabled, nightly at 02:30 (±15 min), only while Jason is logged in (linger off).

**Docs:** `tools/hse-pull/README.md` (the push, the timer), `docs-dev/dev/scraping/hse-api.md` (new), `admin-production-split.md` v1.20 §4, the scraping `CLAUDE.md`. Cross-repo: the stack, through stack#13 (the read-only mount and `HSE_RAW_STORE` on the admin service).

**Next:**
- `2026-12-03-hse-raw-load` (the loader), pending;
- stack#13 (the stack's side);
- 8d (`2026-12-01-admin-split-cutover`).
