# Progression / meta — audit vs CODM + vertical slice (2026-12-21)

Branch `bo6-meta-dec21`. No monetisation: XP is earned only, there is
no currency, no shop, nothing to buy.

## Audit (state on main `420fa0b` before this slice)

| System | CODM shape | Try Hards before | Gap |
|---|---|---|---|
| Player XP / level | XP per match, level cap, rank shown in lobby | `progress.gd` held only best kills + matches; lobby showed a hardcoded `LEVEL 1` | No XP, no level, fake label |
| Unlocks | Guns/perks/attachments unlock by level | All 17 guns, 6 attachment slots, 6 perks usable from minute one | Nothing to earn; gating existing content now would be a regression |
| Missions | Daily/weekly missions paying XP | None | No reason to return tomorrow |
| Medals | Per-match medals (headshot, streaks, MVP…) | Headshot/streak data exists in combat/kill feed, never aggregated | No medal record |
| Loadout | Multiple saved loadouts, primary+secondary+lethal/tactical+perks | One loadout; primary/secondary, attachments on primary only, 2 perks, equipment cycle | Single slot; secondary has no gunsmith; no stat bars/descriptions in UI |
| Gunsmith | Attachment list with pros/cons + stat bars, weapon level gates attachments | Cycle-button per slot, live numeric stats readout, real stat composition (`attachment_defs.gd`) | No descriptions/bars shown; no weapon level |
| Camos | Per-weapon camo grind (kills/headshots → camo tiers) | Arms camo texture only (`fpv_bs_rig`); guns black by locked standard | No weapon camo track (and black-gun standard constrains it) |
| Persistence | Account-backed | `user://progress.cfg` + `loadout.cfg` | Local only (fine for LAN/bots); **bug: equipment/outfit in `Loadout.to_dict()` were never saved by `LoadoutStore`, so equipment reset to FRAG every restart** |
| Match end | XP breakdown, level-up, medal showcase | Winner + K/D table + best | No progression payoff |

## Slice implemented

`scripts/progress.gd` (backwards-compatible: old saves load, best/
matches carry over):

- **Player XP + level 1–50 + rank titles** (RECRUIT → TRY HARD).
  XP: match 100, kill 25, win 150, accuracy 25/50, medal 50,
  daily mission 200. Curve: 400 XP to LV2, +150 per level.
- **Medals** (8): VICTOR, MVP, RAMPAGE (10K), DOMINATOR (20K),
  FLAWLESS (5K/0D), SHARPSHOOTER (60%+, 20+ shots), VETERAN
  (10 matches), CENTURION (100 lifetime kills). Counts persist.
- **Daily missions**: 3 dealt deterministically from the date out of
  a 6-mission pool, progress + completion persist, +200 XP each,
  roll over at midnight.
- **Weapon XP/level 1–20** per gun kind (30 + 20/kill + 50 win,
  attributed to the gun in hand at match end — see limitation).
- **Lifetime stats**: kills/deaths/wins alongside best/matches.
- `record_match_result(stats) -> report` is the one entry point;
  legacy `record_match(kills)` still works.

Wiring:

- Menu lobby card shows real `LV n TITLE · XP x/y · BEST KILLS …`
  (hardcoded `LEVEL 1` deleted).
- Match-end screen (`match_end_ui.gd`) gains a progression block:
  `+XP · LV · breakdown · MEDALS: … · LEVEL UP! …`.
- Loadout screen (`loadout_ui.gd`) gains a meta strip: level/title,
  XP bar, primary weapon level, next rank unlock, medal count, and
  today's three daily missions with progress.
- `LoadoutStore` now persists equipment + outfit (audit bug fix).

Tests: `test/test_progression_meta.gd` (9 tests) — curve, breakdown
math, medals, level-up unlock, persistence round-trip, old-save
migration, mission determinism/rollover, corrupt save, equipment
persistence. Renders: `tools/meta_capture.tscn` →
`out/meta/01-loadout-progression.png`,
`02-match-end-progression.png` (real screens, real recorded data).

## Honest limitations / next steps (not in this slice)

1. **Weapon XP attribution** is the gun in hand at match end, not
   per-kill weapon tracking. Per-kill attribution needs combat to
   tally kills by weapon kind (data exists at kill time).
2. **No headshot/streak medals yet** — combat tracks headshots per
   hit but not a per-match headshot-kill count or best streak.
   Add counters in `player_combat.gd`, then medals are one table row.
3. **Unlocks are rank titles only.** Deliberate: everything is
   currently usable, so level-gating would take content away. If
   gating is wanted, gate *new* content (future guns/attachments)
   or cosmetics, and grandfather existing saves.
4. **Camos**: no weapon camo track. The locked black-gun standard
   means camo would be accent/finish tints; weapon level is the
   natural gate (e.g. finish tiers at weapon LV 5/10/15/20) once a
   tint path exists in the viewmodel.
5. **Loadout**: still one slot, attachments editable on primary
   only, cycle-buttons instead of a gunsmith list with descriptions
   + stat bars. Multiple loadout slots = array in `LoadoutStore`
   + tab row in `LoadoutUI`.
6. **Weekly missions / season** not built; daily pool is 6 deep.
7. Persistence is local `user://` only — correct for bots/LAN;
   account sync is a backend decision, not a client one.
