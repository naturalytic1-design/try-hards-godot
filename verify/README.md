# verify/ — the property ledger and its red runs

## What lives here
- `ledger.tsv` — the property ledger. One row per property: what it
  claims, what files it covers, the command that checks it, the
  seeded-defect red run in `red/<id>.txt` that proves the check can
  fail, and whether it holds.
- `history.tsv` — the sync/run log: every time a property was
  re-checked, when, at which commit, and the result.
- `red/` — the seeded-defect red runs. Each file shows the check
  failing with a FAIL line that names the defect (the defect is
  seeded in a throwaway copy, never in the project).

## The rows
11 rows, all `holds`: 6 Stage-5 kinds (match-state,
match-transitions, match-preconditions, match-postconditions,
match-invariants, match-liveness) + 5 interaction rows
(melee-rate-limit, swap-cancels-reload, respawn-clears-reload,
respawn-clears-ads, grenade-keeps-reload). Rows are verified by
the code read + the GUT suite + the seeded-defect red runs; the
`covers_hash` / `ran_hash` columns record the covered-file set
identity per row (rows covering the same file set share a value).

## History standard
Sync notes in `history.tsv` are history: each note states the
suite result at the commit where the rows were checked. Historical
notes are never edited to claim a later count; a count change
belongs to the commit that changed it.
