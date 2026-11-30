# Review Standards

The written standards a reviewer checks work against. Each standard covers one area, and a reviewer uses one standard per run. That keeps findings focused and comparable between runs. Copied from sertantai-hub's (2026-11-27), which was adapted from sertantai-auth's (itself from sertantai-legal's).

| Standard | Used by | Use on | The one rule that fails it |
|---|---|---|---|
| [code](code.md) | `code-reviewer` | A backend or frontend diff before it is committed or merged | A change that lets a request be authenticated or authorised wrongly, bypasses Ash, or exposes a token, session or secret |
| [plan](plan.md) | `plan-reviewer`, `reviewer` | A plan or session Todo before building | Leaves a design choice to whoever builds it |
| [design](design.md) | `reviewer` | A design doc, or a plan's Decisions section, before building (adopted from sertantai-legal, 2026-11-30) | Proposes one path without the rejected alternatives and why |

Reviews run **only when Jason directs one**.

## Saving

The main session saves each report to `.claude/reviews/<YYYY-MM-DD>-<slug>-<standard>.md`. A re-run adds `-r2`, `-r3` to the name. Never overwrite a report.

## Shared output format

```
### <short name> — <Blocker | Major | Nit>
- Where: <file:line, or section heading>
- Finding: <what is wrong or missing, with evidence>
- Fix: <what would make it pass>
```

- **Blocker**: fails the standard's rule. Don't merge or build on it yet.
- **Major**: a real gap that will cost rework or a later bug if left.
- **Nit**: wording, naming, small clarity gains.

A review reports only findings. If the work passes, the review says `PASS — no findings` and nothing else.

## Triage

The main session answers each finding with **Take** (fix it) or **Contest** (evidence the finding is wrong: a file, a test or a dated decision). Jason decides any Contest he disagrees with. The answers go in the session doc. Each standard gets one re-review after the fixes. Anything still open after that is written down as an accepted trade-off.
