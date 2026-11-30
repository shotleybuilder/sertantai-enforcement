# Design Standard

Adopted from sertantai-legal (2026-11-30) and adapted to enforcement. Use it on a design before anything is built: a design doc in `docs-dev/`, or the Decisions or design section of a plan or session doc.

## Rule

A design passes if a fresh reader can understand the problem, the chosen approach, the options rejected and the risks, and can see how success will be measured.

## The alternatives rule

The design fails if it proposes one path without showing the other workable options and why each was rejected (security, complexity, cost, run time, fit with existing code or with the other sertantai apps). "We considered nothing else" is a Blocker.

## Must cover, where it applies

- **Problem**: what is wrong or missing, with one concrete example (a route, a request, a row, a token).
- **Goals and non-goals**: what this delivers, and what it deliberately doesn't.
- **Approach**: the components and the data flow; which image role (tenant, admin or both); which schema is read or written (`workbench`, `public`, `app`); how it fits the existing pipeline (scrapers, releases, Electric).
- **Source authority**: when sources disagree, which wins and why. That covers regulator pages against stored rows, and the auth contract against an app's own reading of it.
- **What good looks like**: the measures and the tests that decide pass or fail, agreed before building.
- **Alternatives considered**: see the rule above.
- **Risks and limits**: wrong-data risk, security exposure (fail-open paths, leaked secrets or tokens), load and run time, and what's knowingly left out.
- **Backing out**: how to undo it (revert, a migration's `down`, restoring the dev DB, redeploying the previous image).
- **Cross-service**: what auth, the hub, the stack or the other apps must change or be told.
- **Open questions**: listed, each with who decides.

## Also flag

- Claims about the code or data with no evidence (a count, a query, a file path).
- A measure that can't fail, or one that the design's own output defines.
