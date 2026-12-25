# hse-pull

This tool pulls HSE's public register JSON (convictions and enforcement notices) into a local raw store, on Jason's PC.

**Why:** HSE's registers refuse the prod VPS (an Azure Front Door rule; `.claude/reviews/2026-12-02-hse-vps-review.md`) but answer this PC. So HSE is fetched here and stored as HSE sent it. The app parses the store; it never fetches HSE itself. See `docs-dev/architecture/admin-production-split.md` v1.19, §4, "The fallback". This follows sertantai-legal, which keeps legislation.gov.uk's XML in `backend/data/cache/clml/`.

It's standalone Rust (`rust-toolchain.toml`: 1.93.0). It isn't in either app image and doesn't use the app's config or database.

## What it requests

These are the same endpoints and parameters as `lib/ehs_enforcement/scraping/hse/api.ex`. HSE's APIs are written up in `docs-dev/dev/scraping/hse-api.md`: pages are fixed at 10 rows, and cases also take `timeframe=all`. It requests only `/api/` paths; HSE's `robots.txt` disallows the record pages (`/details/` and the like), and the tool never requests them.

| Register | Search | Per record |
|---|---|---|
| Cases (`convictions.hse.gov.uk/api`) | `GetCaseSearchResults` (`timeframe=current`, a year; `history`, 1–10 years) | `GetCaseById`, `GetBreachesByCaseId`, `GetLinkedCasesByCaseId` |
| Notices (`notices.hse.gov.uk/api`) | `GetNotices` | `GetNoticeById`, `GetBreachesByNoticeNo` |

**Politeness:**
- one request at a time, at least 3 s apart;
- at most 1,500 requests a run (`--max-requests`);
- a 30 s timeout;
- the user agent `sertantai-enforcement-hse-pull/<version>`.

**Errors:**
- **403, 429, or a 200 that isn't JSON:** the run stops at once and exits 2, with nothing retried. A block is HSE's decision. Don't run again until someone has looked at the log.
- **5xx and network errors:** retried after 10 s and then 30 s. If they still fail, the call is skipped and recorded. Five failures in a row stop the run (exit 4).
- **Any other 4xx:** skipped and recorded, then retried at most weekly, 3 times in all.

**Exit codes:**

| Code | Meaning |
|---|---|
| 0 | Done, or the cap was reached (`status` says which) |
| 1 | A usage or I/O error, or HSE's JSON changed shape |
| 2 | Blocked by HSE |
| 3 | Another run holds the lock |
| 4 | Too many network failures |
| 5 | The push to the VPS failed (the store and the NAS copy aren't affected) |

## The store (the contract the app reads)

The root is `/var/mnt/ssd/sertantai-enforcement/hse-raw/`, overridden by `--store` or `HSE_RAW_STORE`.

```
cases/<id>/case.json.gz, breaches.json.gz, linked.json.gz
notices/<id>/notice.json.gz, breaches.json.gz
search/<register>/<YYYY-MM-DD>/page-<n>.json.gz    register: cases-current | cases-history | notices
index.jsonl     one line per file written (new or changed)
state.json      catch-up cursors, pending ids, first-seen times, skipped calls, the last run
runs/<UTC>.log  every request: time, status, bytes, ms, x-azure-ref, URL
```

- **Each file** is HSE's response body, unchanged, gzipped with a fixed header (the same bytes always give the same file).
- **Ids:** every byte outside `[A-Za-z0-9_-]` is percent-encoded in the directory name.
- **Unchanged and changed files:** a file is rewritten only when the sha256 of the raw bytes changes. The old version stays alongside as `<name>.<its UTC time>.json.gz`.
- **`index.jsonl`** lines look like this:
  ```json
  {"ts":"…","kind":"case|case_breaches|case_linked|notice|notice_breaches|search","register":"…|null","id":"…|null","path":"cases/4871708/case.json.gz","sha256":"<of the raw bytes>","bytes":1234,"change":"new|changed"}
  ```
  A reader keeps its byte offset into `index.jsonl` and reads only the lines after it to see what's new or changed. It's append-only.
- **The app's reader** is `EhsEnforcement.Scraping.Hse.RawLoader` (session `2026-12-03-hse-raw-load`). It keeps its offset in the `raw_store_cursors` table, reads complete lines only, skips `search` lines, and loads each record from its folder alone (`case.json` carries the search row's fields; so does `notice.json`). The admin image runs it hourly from `HSE_RAW_STORE`; `mix hse.raw_load` runs it by hand. **A change to the layout or the index line is a change to that reader.**
- **The NAS:** after each successful run (exit 0) the store is copied to `/var/mnt/nas/sertantai-data/data/sertantai-enforcement-backups/hse-raw/` (`rsync -rt --inplace --modify-window=1`, never `--delete`). A missing NAS is a warning, not a failure. `--no-backup` skips the copy.

## Commands

```bash
hse-pull catch-up [--notices-since 2024-11-01] [--max-requests N]
hse-pull update [--max-requests N]      # the nightly run
hse-pull status                         # read-only
hse-pull push                           # the store to the VPS, no HSE request
hse-pull update --push                  # a run, then the push (only if it exited 0)
```

- **`catch-up`** walks the cases' current register (a year of convictions) to its end, and the notices newest first until a whole page is older than the cut-off. It goes from each register's saved cursor, storing every page. Cases have no date cut-off: HSE sorts them by offence date, and an offence can come years before its conviction. Each register is then re-read from page 1 until a page holds only known ids, which catches records HSE added during the walk. After that, every new id gets its detail calls. It's resumable: run it again until `status` shows every register `done=true` and nothing pending.
- **`update`** re-reads each register's first pages (at least 2) until a page holds only known ids, then fetches the new ids' details. Then it re-fetches the details of cases first seen in the last 90 days and notices in the last 30 (records get corrected: #41), and retries skipped calls that are due.
- **`--notices-search-only`** (either command) lists the notices but leaves their detail calls pending in `state.json`; a later run without it fetches them. The first catch-up used it (Jason, 2026-12-02): the notice details since 2024-11-01 are about 21,800 calls, a decision of their own. **While notice ids are pending, a plain `update` (and so the timer) starts fetching them**, at up to 1,500 requests a night.
- **The cap** is spent in that order: search pages, then new details, then re-fetches.

The notices' default cut-off is 2024-11-01, because dev's HSE notices thin out from late 2024 (Jason's decision, 2026-12-02). Dev's newest HSE conviction is from 2026-09-11, inside the current register's year, so the current register covers the cases gap. The history register (1–10 years) is left for the backfill.

## The push to the VPS

HSE refuses the VPS, so prod gets the store from here.

**How it's sent.** `hse-pull push`, or `--push` after a successful run, sends the store over SSH in two passes:
1. `cases/`, `notices/` and `search/`;
2. `index.jsonl`, only if pass 1 succeeded.

So the far side never has an index line for a missing file. Each file arrives as a temp file and is renamed into place. Nothing is ever deleted there.

**What stays local:** `state.json`, `runs/` and the lock.

**The lock:** `push` takes the store's lock. While a run holds it, it exits 3, so try later.

**The target:** `--push-target` or `HSE_PUSH_TARGET`. The default is `hse-push:`, an alias in `~/.ssh/config` for the VPS with the key `~/.ssh/hse_push`.

**The key:**
- On the VPS it is one `authorized_keys` line:
  `restrict,command="/usr/bin/rrsync -wo -no-del /home/jason/sertantai-data/enforcement/hse-raw" ssh-ed25519 … hse-push`.
- It can only write into that folder: no shell, no reading, no deletes, and no paths outside the folder. All of that was tested on 2026-12-02.
- It has no passphrase, so the timer can use it.

**On the VPS:** the folder is `/home/jason/sertantai-data/enforcement/hse-raw/`. The stack mounts it read-only into the admin container as `HSE_RAW_STORE`.

**Backing out:**
- delete that `authorized_keys` line on the VPS (a backup is at `~/.ssh/authorized_keys.bak-hse-push-20261202`);
- then delete `~/.ssh/hse_push*` here and the `hse-push` block in `~/.ssh/config`;
- the VPS folder is deleted by hand.

## Install, schedule, back out

```bash
./install.sh                                  # build, install to ~/.local/bin, link the units (timer NOT enabled)
systemctl --user enable --now hse-pull.timer  # nightly at 02:30 (Jason's go)
./install.sh --uninstall                      # disable, and remove the units and the binary
```

- **The unit runs `update --push`**: each night it fetches new list pages and up to the cap of pending details, backs up to the NAS, then pushes to the VPS. Enabled 2026-12-03 (Jason). The 6,940 notice details pending after the catch-up drip in at up to 1,500 requests a night (about 10 nights), by Jason's choice.
- **Linger is off.** The timer runs only while Jason is logged in, and a missed night runs at the next login (`Persistent=true`).
- **Backing out:**
  - `--uninstall` removes the timer, the units and the binary;
  - the store and its NAS copy are deleted by hand, with Jason's go;
  - the app's hourly loader reads whatever arrives; without this tool it just finds nothing new.

## Development

```bash
cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test
```

The tests never reach HSE. They run the CLI against a `tiny_http` stand-in (`tests/pull.rs`).

The fixtures in `tests/fixtures/` are copies of the app's HSE API fixtures (`test/fixtures/hse/api/*.json`), so this crate stands on its own.

The repo's git hooks and CI don't run cargo yet. Run the three checks above before committing.
