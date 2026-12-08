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

## The rows (as of fill round 3, commit 207bb3e)
11 rows, all `holds`: 6 Stage-5 kinds (match-state, match-transitions,
match-preconditions, match-postconditions, match-invariants,
match-liveness) + 5 new rows from fill round 3 (melee-rate-limit,
swap-cancels-reload, respawn-clears-reload, respawn-clears-ads,
grenade-keeps-reload — the round-2 break-it fixes, verified at
commit 72bd45f). GUT 51/51 at 207bb3e (the C5 cycle test).

## covers_hash / ran_hash — NOT independently reproducible (known gap)
The `covers_hash` column (and `ran_hash`, which holds the same value)
is a 20-hex value per covered-file set: all rows covering exactly
`scripts/player_combat.gd` share `beff7ce6bd6ead12`; the Stage-5 rows
covering `{menu_controller.gd, player_combat.gd}` share
`fcde18da54cb803f` regardless of order. No script in the repo
documents how the hash is computed, and it does not reproduce from
any of these candidates (tried by the round-3 loop judge and again
in triage): sha256 / md5 / sha1 of the covered file(s), sha256 / md5 /
sha1 of the covers string (plain, comma-joined, newline-terminated),
the git blob hash, sha256 of the red file. Treat the column as a
trust-me value, not as a binding proof: the rows are verified by the
code read + the GUT suite + the seeded-defect red runs, not by the
hash. If someone re-derives the scheme, record it here and re-verify
every row against it. Do not rewrite the historical values to fit a
new scheme — that would falsify the check history.

## Sync notes — read them as history
The sync notes in `history.tsv` say "GUT 50/50 green" — that was
true at 72bd45f, when the rows were checked. At 207bb3e the suite is
51/51 (fill round 3 added the C5 cycle test). Do not edit the
historical notes to claim 51/51 at 72bd45f; the count change belongs
to the round-3 commit message, not to the ledger history.
