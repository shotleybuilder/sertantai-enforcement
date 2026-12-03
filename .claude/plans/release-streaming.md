# Plan: Release streaming (#38), plus the raw-store hardening

**Type:** `bugfix` · **Resumes:** `2026-12-02-release-streaming` (pending stub) · **Issue:** #38 (feeds 8d)
**Added scope:** stack's ask on stack#13 (2026-12-03): the HSE raw loader treats the store's files as untrusted.
**Version:** none. The repo has no `.claude/versions/` (brief #43).
**Open briefs:** #42 (version baseline) and #43 (roadmap); not taken.
**GlitchTip:** no enforcement project.

## Context

**Why.** 8d gives the admin container a memory limit, and today's compose allows 1g. The first full dev release (92,287 items) peaked at 1.8 GB for the draft, 2.6 GB for the checks, and 4.3 GB with Publish in the same VM. All three hold whole tables in memory.

**Where memory goes** (read 2026-12-03):
- **`Draft.collect/3`** reads every changed row of all six tables as full Ash records at once, then builds `items` with a frozen copy of each, and keeps both lists while it inserts.
- **`Checks.context/2`**:
  - takes every item, each with its full frozen `row`, from `Releases.items/2`, which is one `Ash.read`;
  - reads the published copy of every row (`Published.rows_by_id`) as full records;
  - is shared by all seven checks.
- **`Releases.verify_hash/2`** reads every item again, inside Publish.
- **`Publish`** holds:
  - the items twice (its own read and `verify_hash`'s);
  - a map of every before-image;
  - the upserts grouped by table.

  It does all of this in one transaction.

**Constraint kept:** `Frozen.items_hash/1` sorts by `(source_table, row_id)` and joins `table:id:sha` with `\n`. `row_id` is a `uuid`, and Postgres orders uuids byte-wise, the same as Elixir sorts their strings. So the hash can be computed incrementally over items read in that order, and gives the same value. Stored hashes stay valid.

**The loader gaps** (`Scraping.Hse.RawStore`):
1. **Paths:** the `path` in an index line is used unchecked (`Path.dirname` → `Path.join(store, …)`), so a line containing `../` reads outside the store.
2. **Decompression:** `:zlib.gunzip/1` has no cap, so a gzip bomb could exhaust memory.
3. **The index:** `read_from/2` reads the whole rest of the index into memory, and a line has no length limit.

## Approach

### A. Releases: work in chunks, never a whole table

1. **`Releases.stream_items(release, actor, opts)`:**
   - streams a release's items ordered by `source_table` and `row_id`;
   - uses `Ash.stream!` with keyset pagination, in batches of 1,000;
   - an optional `select` leaves out `row` and `before_image` when they aren't needed.
2. **`Frozen.items_hash`** gets an incremental form: `hash_init`, `hash_update(state, items)` and `hash_final`, using the `:crypto.hash_*` functions. The same separator rule makes it byte-identical to today's. `items_hash/1` stays as a wrapper; a test proves the two forms agree.
3. **Draft:** a loop per table:
   - stream the changed rows with `Ash.stream!` (same filters);
   - per chunk: freeze, hash, `bulk_create` the items, then add to the counts and the max watermark.

   It keeps only the counts, the watermark and the item keys. `items_hash` is computed afterwards by streaming the inserted items in hash order, inside the same transaction, so there's one rule for it. The transaction and the "nothing to release" rule stay.
4. **Checks**, split into two kinds:
   - **id-level** (Integrity, Duplicates, ReviewQueues, Ai, and Counts' totals) need only the ids. The context becomes `by_table` with `upsert`/`delete` **id lists**, from a stream with `row` left out. About 100k uuids is a few MB.
   - **row-level** (Validity, Regressions, and Counts' "already published") get a new optional callback, `chunk(acc, table, items, published)`, plus `finish(acc)`. `Checks.run` streams the items per table in chunks of 1,000 and reads the published copies per chunk (`Published.rows_by_id`).
   - Each check's results and `detail` shape are unchanged, and so is `Checks.version` (the result is the same).
5. **`verify_hash`** streams: it re-hashes each row as it goes, feeds the incremental hash, and counts the tampered rows.
6. **Publish**, still in one transaction:
   - `verify_hash` (streamed);
   - the before-images, per table per chunk: stream the items, read the published rows for the chunk, then `bulk_create :store_before_image` for the chunk;
   - `Apply.upsert!` per table per chunk, parents first;
   - `Apply.purge!`, children first (ids only);
   - `refresh_metrics!`;
   - `mark_holds_released!` keeps a set of the carried `{table, id}` keys only.
7. **Rollback** (`rollback.ex`) is checked for the same pattern and given the same treatment if it reads every item.

### B. Raw store: treat the files as untrusted

- **`records/1`** accepts a line only if its `path` is relative and safe (`Path.safe_relative/1`) and has the shape `cases/<id>/<file>` or `notices/<id>/<file>`. That means one segment for the id, no `..`, and the file name in the known set. A bad line is logged and skipped, and the cursor moves past it.
- **`read_json`** inflates through a streaming `:zlib` inflate with a cap, 16 MB by default. That's thousands of times the largest file in the store, which is about 1 KB gzipped. Over the cap is `{:error, {:too_large, path}}`.
- **`read_new`** reads the index in bounded chunks: at most `max_lines × 64 KB`, and 4 MB per read. A line longer than 64 KB is `{:error, {:line_too_long, offset}}`.

## Scope

**In:**
- `lib/ehs_enforcement/enforcement/releases/`: `draft.ex`, `checks.ex` and `checks/{counts,validity,regressions,…}.ex` (only where the context changes), `publish.ex`, `frozen.ex`, `rollback.ex` if needed;
- `releases.ex` (`stream_items`, the streamed `verify_hash`);
- `lib/ehs_enforcement/scraping/hse/raw_store.ex`;
- tests, and the docs below.

**Out:**
- the release resources' schema (no migration);
- the releases UI and API;
- Publish's single-transaction design;
- the 8d compose and its memory limit.

**Image role:** admin only, since releases and the loader run only there.

**Cross-service:** none. Stack's mount (stack#13) is unchanged; stack is told the hardening is done.

## Measuring

- **A memory test** (`@tag :memory`, excluded by default and in CI). It seeds about 90,000 rows in the test DB with `bulk_create` (offenders, cases and notices, sized like dev), then runs draft, checks and publish. A sampler process records each phase's peak `:erlang.memory(:total)`.
- **The baseline:** before any change, the same test records today's peaks, so before and after are measured the same way.
- **Optional, with Jason's go:** a real release in dev (a dev DB write). It is small now that the full release is done, so the test is the real measure.

## Pass rule (fixed)

1. **The release tests are unchanged and green:** the release, checks, publish, rollback and API tests, with no change to their expectations. The checks' results on the existing fixtures are identical.
2. **The incremental `items_hash`** equals `Frozen.items_hash/1` on the same items, including a 0-item and a 1-item case. A release drafted before the change still verifies.
3. **The memory test:** each phase's peak is **≤ 512 MB** with about 90k rows, against a baseline recorded in the session doc.
4. **The raw-store tests:**
   - a `../` path, an absolute path, an unknown file name and a too-deep path are each skipped and logged;
   - a gzip bomb (over the cap) is an error, the cursor moves past it and the rest of the batch still loads;
   - a line over 64 KB is an error;
   - all existing loader tests stay green.
5. **The profile's Checks pass:** both roles' tests, compile, format, credo, `ash.codegen --check`, dialyzer, sobelow and deps-audit.
6. **The close:** the hooks pass, `session_index.py --check` is clean, and `git status` is clean.

**The stop.** Back to Jason if:
- the 512 MB target isn't reachable without changing Publish's single transaction;
- a check's results would change;
- the incremental hash can't match the stored one;
- 6 hours pass.

## Todos (bugfix phases)

- ⬜ Diagnose: the memory test, and today's baseline peaks per phase
- ⬜ Fix: `stream_items`, the incremental `items_hash`, and the streamed `verify_hash`
- ⬜ Fix: the draft per table per chunk
- ⬜ Fix: the checks (an id-level context, and chunked row-level checks)
- ⬜ Fix: Publish (and Rollback) per chunk
- ⬜ Fix: the raw store's path, inflate and line limits, with tests
- ⬜ Verify: the profile's Checks; the memory test after the change, with peaks recorded for 8d; the docs (design doc §4.4, scraping CLAUDE.md, CHANGELOG)
- ⬜ Close (closes #38; tell stack the hardening is done)

## Agents

`sertantai:summariser` for long check output. No Fable calls.

## Runs that write (each Jason's go)

- the optional dev release;
- the push to GitHub.

No migration is expected.

## Time box

6 hours of session time.
