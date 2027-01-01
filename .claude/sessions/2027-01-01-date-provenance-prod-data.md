---
session: Date Provenance Prod Data
type: ops
status: pending
opened: 2027-01-01
version: "0.5"
depends_on: [2026-11-30-enforcement-date-provenance]
---

# Session: Date Provenance Prod Data (PENDING)

## Problem

`2026-11-30-enforcement-date-provenance` changed 3 case rows in the dev `workbench` only. Prod's `workbench` needs the same changes, then a release to carry them to `public`. Fold this into the next batched deploy, as a data step after the image that carries dc20006b–65b61631 is live (the fixes themselves need no data step).

The changes, by `regulator_id` (prod ids are different UUIDs):

1. **NRW:** `nrw_20240106_541206cb`: `:correct_dates` to hearing and action date 2025-01-06 (the article says "sentenced on Monday 6 January", published 15 January 2025). Check first that prod holds it with 2024-01-06.
2. **ORR Berkhampstead:** `orr_2015_london_birmingham_railway_limi_00000000` and `orr_2015_jss_rail_limited_sisk_rail__00000000`: unarchive each one's offender if archived, then the case, then `:correct_dates` to 2015-04-24 (ORR's press release date; no court date published). Check first that prod holds both archived with no dates.
3. **Not to do:** `orr_2015_balfour_beatty_rail_ltd_00000000` stays archived (the wrong defendant: it was BAM Nuttall's prosecution). MCA Bailey stays archived.

The dev script, for the release eval in the prod admin container (actor `Actor.system("mix:date_provenance")`; it raises unless it finds exactly the 2 archived, undated rows):

```elixir
require Ash.Query
alias EhsEnforcement.Enforcement.{Case, Offender}
alias EhsEnforcement.Admin.Actor
actor = Actor.system("mix:date_provenance")
ids = ["orr_2015_london_birmingham_railway_limi_00000000", "orr_2015_jss_rail_limited_sisk_rail__00000000"]
date = ~D[2015-04-24]

rows =
  Case
  |> Ash.Query.for_read(:read_archived, %{}, actor: actor)
  |> Ash.Query.filter(regulator_id in ^ids and not is_nil(archived_at) and is_nil(offence_action_date))
  |> Ash.read!()

if length(rows) != 2, do: raise("expected 2 archived undated rows, got #{length(rows)}")

for r <- rows do
  [o] =
    Offender
    |> Ash.Query.for_read(:read_archived, %{}, actor: actor)
    |> Ash.Query.filter(id == ^r.offender_id)
    |> Ash.read!()

  if o.archived_at, do: {:ok, _} = o |> Ash.Changeset.for_update(:unarchive, %{}, actor: actor) |> Ash.update()
  {:ok, r} = r |> Ash.Changeset.for_update(:unarchive, %{}, actor: actor) |> Ash.update()
  {:ok, _} = r |> Ash.Changeset.for_update(:correct_dates, %{offence_hearing_date: date, offence_action_date: date}, actor: actor) |> Ash.update()
end
```

The NRW row is the same `:correct_dates` call on the one live case, with 2025-01-06.

## Todo (draft, to plan)

- ⬜ Read-only: the 3 rows' state in prod `workbench` (dates, `archived_at`, their offenders)
- ⬜ Run: the NRW correction and the ORR restore in the prod admin container (**prod write: Jason's go**)
- ⬜ Verify: one `correct_dates` event per row in `workbench.events`; then a release from `/admin/releases` (its validity check passes; Jason approves)
- ⬜ Close

## Parking list

## Findings

| # | Sev | Where | Finding | Triage | Fix |
|---|---|---|---|---|---|

## Agent use

| Date | Agent | Model | Task | Tokens | Outcome |
|---|---|---|---|---|---|
