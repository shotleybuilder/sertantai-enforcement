# Plan: HSE from prod, part 1: push the raw store to the VPS

**Type:** `ops` · **Resumes:** `2026-12-02-hse-from-prod` (pending stub) · **Issue:** #18 (feeds 8d)
**Version:** none. The repo has no `.claude/versions/`; that's brief #43.
**Open briefs:** #42 (version baseline) and #43 (roadmap); not taken here.
**GlitchTip:** no enforcement project.

## Context

**Why.** HSE refuses the prod VPS, so `tools/hse-pull` (session `2026-12-02-hse-raw-pull`, closed partial) stores HSE's raw JSON on Jason's PC. Prod's admin app needs those files.

The route was decided on 2026-12-02 and recommended to Jason:
- **The push:** an rsync over SSH from the PC to a folder on the VPS. Two passes, record files first and `index.jsonl` last, and never `--delete`.
- **The key:** a dedicated key restricted to that one folder.
- **The mount:** the folder is mounted read-only into the admin container only.

**Jason's choices (2026-12-02):**
- this session does **the push**;
- **the loader** (`Scraping.Hse.RawStore`, and the `NoticeProcessor` refactor, since it re-fetches from HSE itself) is its own session.

**Carried in:** the catch-up from `hse-raw-pull` is still running. At the last check, notices were on page 242 of about 1,090 and nothing had been skipped.

**Aim:** `hse-pull` pushes the store to a restricted folder on the VPS after each successful run, and the stack has a brief to mount that folder read-only into the admin container.

## Approach

### 1. Check the carried catch-up (first todo)

- **Checks:**
  - every register `done`;
  - no skips or blocks in the run logs;
  - the NAS copy's file count equals the store's.
- **Jason decides:**
  - whether to fetch the ~10,900 pending notice details;
  - whether to enable the timer. A plain `update` fetches pending details, so if the answer on the details is "not yet", the timer's unit gets `--notices-search-only`.

### 2. `hse-pull --push` (Rust, `tools/hse-pull/`)

**How it's run:**
- the global flag `--push`: after a successful run (exit 0) and its NAS backup, push the store;
- a new subcommand `push`: push only, with no HSE request.

**Where it goes:** `--push-target` / `HSE_PUSH_TARGET`, an rsync destination. The default is `hse-push:`, an SSH host alias in `~/.ssh/config` that names the VPS and the dedicated key `~/.ssh/hse_push`. With `rrsync`, the remote root is the folder itself, so the target needs no path.

**What's pushed:** `cases/`, `notices/` and `search/` (pass 1), then `index.jsonl` (pass 2). Not pushed: `state.json`, `runs/`, `.lock` and temp files. Prod has no use for them.

**The two passes:**
1. `rsync -rt --delay-updates --exclude=… <store>/ <target>` for the record and search files;
2. `rsync -t <store>/index.jsonl <target>`, only if pass 1 succeeded.

Each rsync file lands as a temp file renamed into place, so a reader never sees half a file. The index arriving last means an index line can't point at a missing file.

**Flags:** never `--delete`. `-e "ssh -o BatchMode=yes -o ConnectTimeout=20"`, so it never prompts.

**Failure:**
- a failed push exits **5** (a new code), logged in the run log;
- the store and the NAS copy aren't affected;
- the next push sends whatever is missing.

**Code:**
- `src/push.rs` with a pure `rsync_passes(store, target) -> [Vec<String>; 2]` (testable) and `push(store, target)`;
- the CLI wiring in `lib.rs`.

**Tests:**
- unit: pass 1 excludes the index, state, runs and lock; the index comes in pass 2 only; there's no `--delete` anywhere;
- integration: `push` to a local temp dir gives the same record files plus `index.jsonl`, and no `state.json` or `runs/`;
- a second push copies nothing new, and the modification times are unchanged;
- an unwritable target exits 5 and the store is unchanged;
- `catch-up --push` against the mock pushes after the run;
- a failed run (exit 2) doesn't push.

**Checks:** `cargo fmt --check`, `clippy -D warnings`, `cargo test`.

### 3. The VPS side (prod, each Jason's go)

**First, read-only:** `ssh sertantai-hz` to check that `rrsync` exists (`/usr/bin/rrsync`, rsync ≥ 3.2.4) and to see the free disk space.

**The folder:** `/home/jason/sertantai-data/enforcement/hse-raw/`. It needs no sudo, and it's readable by the container (mode 755 on the folders, 644 on the files).

**The key:** a new ed25519 key `~/.ssh/hse_push` on the PC. It has no passphrase, because the timer runs unattended; its only power is writing to that folder.

**The `authorized_keys` line** for user `jason`:

```
restrict,command="/usr/bin/rrsync -wo /home/jason/sertantai-data/enforcement/hse-raw" ssh-ed25519 … hse-push
```

`-wo` makes it write-only, and `restrict` turns off forwarding, the pty and the like.

**The `~/.ssh/config` alias** `hse-push`: HostName `46.224.29.187`, User `jason`, IdentityFile `~/.ssh/hse_push`, IdentitiesOnly.

### 4. The stack brief (a GitHub issue on sertantai-stack, Jason's go)

**Prod** (lands with 8d):
- `sertantai-enforcement-admin` gets the volume `/home/jason/sertantai-data/enforcement/hse-raw:/data/hse-raw:ro` and `HSE_RAW_STORE=/data/hse-raw`;
- nothing on the tenant service.

**Dev:** the same mount of `/var/mnt/ssd/sertantai-enforcement/hse-raw` on `enforcement-admin`.

The brief notes:
- the store's contract (`tools/hse-pull/README.md`);
- that the folder only ever grows;
- that the loader, in the next enforcement session, reads `HSE_RAW_STORE`.

I don't edit the stack repo.

### 5. Docs and the next stub

- The README (`--push`, `push`, the target, exit 5, the key setup and how to back it out).
- `admin-production-split.md`: the transfer's details in §4 "The fallback".
- A new stub `2026-12-0x-hse-raw-load` (the loader). The 8d stub points at both.

## Scope

**In:**
- `tools/hse-pull/` (`push.rs`, `lib.rs`, tests, README; the systemd unit only if Jason decides about the details);
- `admin-production-split.md`;
- the session docs and a new loader stub;
- on the VPS: one folder and one `authorized_keys` line;
- on the PC: `~/.ssh/hse_push` and the alias.

**Out:**
- the loader and any Elixir change;
- the stack's compose (the brief only);
- deploying the admin image;
- the note to HSE (it moves to the loader stub);
- enabling the timer, unless Jason says so in todo 1.

**Image role:** none now. The admin image mounts the folder later, read-only, through the stack.

**Cross-service:** the stack, through the brief: a compose volume and an env var on the admin service. Auth, the hub and nginx are untouched.

## Pass rule (fixed)

1. The catch-up checks from §1 are recorded, and Jason's two decisions are logged.
2. `cargo fmt --check`, `clippy --all-targets -D warnings` and `cargo test` pass, with every test named in §2 present.
3. **The key is restricted** (Jason's go). With the `hse-push` key:
   - `ssh hse-push true` is refused or does nothing;
   - an rsync aimed outside the folder lands inside it;
   - a read (`rsync hse-push:index.jsonl .`) is refused.
4. **The first push** (Jason's go):
   - the remote record-file count equals the local count (cases, notices and search);
   - the remote `index.jsonl` matches the local one byte for byte (sha256);
   - a second `hse-pull push` transfers 0 files (`--stats`).
5. The stack issue is filed (Jason's go) and linked in the session doc and the 8d stub.
6. The hooks pass, `session_index.py --check` is clean, and `git status` is clean.

**The stop.** Back to Jason if:
- `rrsync` is missing or older than 3.2.4 (installing it needs sudo on prod);
- the VPS is short of disk;
- anything on prod beyond the folder and the key would need changing;
- a push fails twice for the same reason;
- it reaches 4 hours of session time.

## Todos (ops phases)

- ⬜ Check: the carried catch-up (§1); Jason decides on the notice details and the timer
- ⬜ Build: `hse-pull --push` and `push` (two passes, exit 5), with its tests; fmt and clippy
- ⬜ Prepare: the `hse_push` key and alias on the PC; read-only check of the VPS (rrsync, disk) — Jason's go
- ⬜ Apply: the VPS folder and the restricted `authorized_keys` line; verify the restriction — Jason's go
- ⬜ Apply: the first push, and a second to show it's incremental — Jason's go
- ⬜ Docs: the README, the design doc, the stack brief (filed: Jason's go), the loader stub, the 8d stub
- ⬜ Close

## Agents

`sertantai:summariser` for long output, if any. No Fable calls.

## Runs that write or reach outside (each Jason's go)

- SSH to prod: the read-only check, then creating the folder and adding the key line.
- Every push to the VPS.
- Any live HSE request, and enabling the timer.
- Filing the stack issue.
- The push to GitHub.

## Backing out

- Remove the `authorized_keys` line, which kills the key, then delete `~/.ssh/hse_push`.
- The VPS folder is deleted by hand, with Jason's go.
- `--push` is opt-in, so the tool works without it.

## Time box

4 hours of session time.
