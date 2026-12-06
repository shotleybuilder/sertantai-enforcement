# Plan: Hub51 Recopy

**Type:** `ops` · **Session:** `2026-12-06-hub51-recopy` (pending → active) · **Issue:** hub#51
**Aim:** bring enforcement's three devkit copies back to byte-identical with the hub masters, so the drift check's DEPLOY and INDEX columns pass.
**Version:** none: the repo has no `.claude/versions/` yet (drift's ROADMAP: MISSING, and the open brief #43). This is fleet devkit upkeep, not a roadmap row.

## Context

8d held our deploy scripts back so the cutover ran on the code it was rehearsed with. 8d closed 2026-12-06. Since our copies, the hub changed:
- `devkit/deploy/lib.sh` and `deploy-prod.sh`: `3e898e5` (hub#51, a generic `EXTRA_IMAGES` list) and `04b8641` (`--rollback` leaves an extra older than the tag on its running tag); 84 diff lines each.
- `devkit/sessions/session_index.py`: 173 diff lines (drift's INDEX: DRIFT).

**Back-compat, checked:** the master says "a conf with `ADMIN_IMAGE` and no `EXTRA_IMAGES` means `EXTRA_IMAGES=admin`", and `PROD_ADMIN_SVC`/`PROD_ADMIN_CTR` are what it reads. No function our scripts call was removed from either file. So `deploy.conf`, `deploy-prod.conf` and `deploy-prod.local.sh` stay as they are. `release.sh` is already identical.

## Steps

1. Copy the three masters over ours: `scripts/deployment/{lib.sh,deploy-prod.sh}`, `scripts/maintenance/session_index.py`; `cmp` each.
2. Read-only proofs:
   - `deploy-prod.sh --check-only` (ssh, read-only): passes, and sees both services;
   - `deploy-prod.sh --help`: the admin options are still listed;
   - `bash -n` on every script in `scripts/deployment/`; `shellcheck` if installed;
   - `test-container.sh` and `rehearse-cutover.sh` only `source lib.sh` for `BACKEND_IMAGE`/`ADMIN_IMAGE`/`DEV_*_CTR`: a `bash -c 'source lib.sh; echo …'` shows them set;
   - `session_index.py --check` clean and the build at 0 warnings (any new warning fixed in the doc, or a `session-index.conf` if the brief's keys are needed).
3. The README in `scripts/deployment/` if it names the old admin wording.
4. `devkit/drift.sh --repo enforcement` (from the hub, read-only): DEPLOY and INDEX pass.

## Pass rule (fixed)

1. The three files `cmp` equal to the masters.
2. `--check-only` passes against prod; `bash -n` passes on every deployment script; lib.sh sets the four image and container values.
3. The index check is clean, and the build shows 0 warnings.
4. Drift: DEPLOY PASS and INDEX PASS for enforcement.
5. The git hooks pass on the commit; `git status` clean.

**The stop:** any proof fails, or a conf or local file needs a change beyond the README: back to Jason.

## Todos

- ⬜ Recopy lib.sh, deploy-prod.sh and session_index.py from the hub masters; byte-identical check
- ⬜ Prove: `--check-only`, `bash -n`, lib.sh values, index check, drift DEPLOY/INDEX
- ⬜ Close

## Scope

- **In:** the three files; the deployment README if needed; the session doc.
- **Out:** the confs and `deploy-prod.local.sh` (unchanged); the other drift items (#42, #43: version floors, roadmap: their own sessions); the hub (read only).
- **Image roles:** none (scripts only). **Cross-service:** none.

## Runs that write

- Pushing the commits: Jason's go. (`--check-only` only reads prod.)

## Agents

None.

## Time box

30 minutes.
