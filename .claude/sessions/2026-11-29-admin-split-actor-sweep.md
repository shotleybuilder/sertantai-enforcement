---
session: Admin split step 4c (actor sweep and strict authorisation)
type: feature
status: pending
opened: 2026-11-29
issue: "#18"
depends_on: 2026-11-29-admin-split-policies
---

# Session: Admin split step 4c, actor sweep and strict authorisation (PENDING)

## Problem

Step 4a (`2026-11-29-admin-split-policies`, D5 b) left the admin image's domains on `authorize :when_requested`. Requests and entry points pass an actor, but deep calls that don't receive one aren't checked:
- they pass `Admin.Actor.opts(actor)`, about 45 sites, one grep target;
- or they pass no actor at all: mix tasks, the AshOban trigger bodies' inner calls, the processors' after-actions, about 74 lib files;
- and the 46 test files make about 625 calls with no actor.

4c threads a real actor through all of them and flips the admin image to `:by_default` (`config/config.exs`, `:ash_authorize`), so a call without an actor is refused.

## Draft todo

- ⬜ Plan: the list, by file. Mix tasks take `system("mix:<task>")`; every `Admin.Actor.opts/1` caller gets the actor from its caller; decide `DataCase`'s default actor helper
- ⬜ Build: thread the actor through lib, then delete `Admin.Actor.opts/1`
- ⬜ Build: the tests pass actors (never `authorize?: false`)
- ⬜ Build: flip the admin image to `:by_default`; both roles green
- ⬜ Verify in dev: a scrape per reachable regulator, the Oban triggers (Jason's go)
- ⬜ Close
