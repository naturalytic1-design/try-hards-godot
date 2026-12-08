# Play stream — integration note for the rebuild lead

Owner: Play stream. Files: `scripts/match_controller.gd`,
`test/test_match_controller.gd`, `tools/probe_match_cycle.gd`.
Branch: `100x/pvp-rebuild`. Do not push to GitHub (lead integrates).

## What is built

`MatchController` (`class_name MatchController`, extends `Node`) — the
match state machine LOBBY → PLAYING → ENDED, plus:

- **Timer**: 5:00 (`MATCH_LENGTH_SECS = 300.0`, matches
  `GameConfig.MATCH_LENGTH_SECS`). Counts down only while PLAYING,
  emits `time_changed(secs_left)` each second.
- **Score**: kills/deaths per combatant (human + bot), owned by the
  controller — the single source of truth. `PlayerCombat.kills` stays
  as the HUD mirror only.
- **Death + respawn**: 3 s respawn delay (`RESPAWN_DELAY_SECS`),
  3 s spawn protection (`SPAWN_PROTECTION_SECS`), respawn at a
  spread-out spawn point (farthest from live enemies).
- **Win**: first to 10 kills (`KILLS_TO_WIN`) ends the match at once;
  otherwise most kills at time-up (tie → fewest deaths → earliest
  last kill → host first).
- **Kill feed**: `kill_feed(killer_name, victim_name, weapon_name,
  killer_is_bot, victim_is_bot)` signal + `get_kill_feed()` (last 5).
- **Bot filler**: target 5 combatants total; bots =
  `max(0, 5 - human_count)`. Solo host → 4 bots named `BOT-1`..`BOT-4`
  (`is_bot = true`). Each human join removes one bot
  (highest-numbered first); each leave refills one.
- **Match end**: `match_ended(winner_id, winner_name, reason)`
  (`"kill_limit"` | `"time_up"`), `get_standings()` (kills desc,
  deaths asc), `play_again()` (fresh match, same roster),
  `quit_to_home()` (LOBBY, roster cleared).
- **Net**: `get_snapshot()` / `apply_snapshot(d)` — replicate
  per-player `{id, name, is_bot, kills, deaths, alive, health}` plus
  `{state, time_left, winner_id, winner_name, end_reason}`. Host is
  the only writer of score; clients never call `record_kill`.

## Exact API / signals (UI + Net + Map)

Signals: `match_started`, `match_ended(winner_id, winner_name,
reason)`, `kill_feed(killer_name, victim_name, weapon_name,
killer_is_bot, victim_is_bot)`, `score_changed(player_id, kills,
deaths)`, `player_died(player_id)`, `player_respawned(player_id)`,
`respawn_ready(player_id, spawn_point)`,
`time_changed(secs_left)`, `bots_needed_changed(count)`,
`returned_home`.

Methods: `add_local_player(name="YOU")`, `add_player(id, name,
is_bot)`, `remove_player(id)`, `on_human_joined(peer_id, name)`,
`on_human_left(peer_id)`, `start_match(length=300.0)`,
`play_again()`, `quit_to_home()`, `record_kill(killer_id, victim_id,
weapon_kind)`, `record_death(victim_id, weapon_kind, killer_id="")`,
`record_damage(victim_id, attacker_id, damage, weapon_kind)`,
`set_health(id, hp)`, `set_player_position(id, pos)`,
`is_alive(id)`, `is_spawn_protected(id)`, `get_kills(id)`,
`get_deaths(id)`, `get_standings()`, `get_kill_feed()`,
`pick_spawn_point(avoid_positions=[])`,
`get_snapshot()`, `apply_snapshot(d)`, `desired_bot_count()`.

## What the lead must wire in main.gd

```gdscript
var match_controller := MatchController.new()
match_controller.name = "MatchController"
add_child(match_controller)
match_controller.add_local_player("YOU")
# Net: on_human_joined(peer_id, name) / on_human_left(peer_id).
# Bots: listen for bots_needed_changed(count); spawn/remove
# BotSpawner bots to match (roster entries are data only).
# On PLAY (after the MenuController state flip):
match_controller.start_match()
```

Death/kill attribution — the damage path reports INTO the
controller (it never rewrites the damage path):

- Player (or bot, once bots report) kills: `PlayerCombat.hit_confirmed`
  fires with `killed=true` on the shooter's combat →
  `record_kill("<shooter_id>", "<victim_id>", combat.current_weapon)`.
  The victim id must come from the call site (the raycast hit);
  `hit_confirmed` alone does not name the victim — see gap below.
- Player dies: `combat.died` → `record_death("local",
  WeaponDefs.WeaponKind.AK)`; the killer is the last attacker from
  `record_damage` within 5 s, else `"WORLD"`.
- Bot fire must report each hit so bot kills of the player are
  attributed: in `BotController._try_shoot`, before `apply_damage`,
  add `match_controller.record_damage("local", <my_bot_id>,
  BOT_SHOT_DAMAGE, WeaponDefs.WeaponKind.AK)`.

## Small edits the lead must make in files Play may not touch

1. **`scripts/player_combat.gd` — respawn delay.** `_die()` uses
   `GameConfig.RESPAWN_DELAY_SECS` (0 = instant, as shipped).
   Add an exported `respawn_delay_secs` defaulting to the const, use
   it in `_die()`, and let the controller set it:
   `combat.respawn_delay_secs = MatchController.RESPAWN_DELAY_SECS`.
   Until then the controller still schedules the respawn
   (`respawn_ready`) but the player respawns instantly.
2. **`scripts/player_combat.gd` — spawn protection.** At the top of
   `apply_damage`: `if match_controller != null and
   match_controller.is_spawn_protected("local"): return false`.
   Same check in `BotController.apply_damage` for bots (keyed by bot
   id). Until then, protection is tracked but not enforced against
   live bot fire.
3. **`scripts/player_combat.gd` — spread-out respawn point.**
   `_respawn()` teleports to `ArenaBuilder.random_spawn()`. After the
   `respawned` signal, move the player to the controller's pick:
   `movement.global_position =
   match_controller.pick_spawn_point(live_enemy_positions)`.
   (`respawn_ready` already carries that point.)
4. **Kill attribution gap (needs a Gun/lead decision).**
   `PlayerCombat.hit_confirmed(damage, headshot, killed)` does not
   name the victim, so the lead must capture the victim id at the
   `_fire_hitscan` call site (the raycast `collider`) and pass it to
   `record_kill`. A one-line hook in `player_combat.gd` (e.g. emit
   the collider, or call the controller directly from `_on_kill`
   with the victim) closes this. Without it, player kills of bots
   still increment `combat.kills` (HUD) but the controller's
   replicated score / kill feed / win condition cannot see them.
5. **Map:** keep `ArenaBuilder.SPAWNS` current, or set
   `match_controller.spawn_points` to the new map's list (same
   contract: flat, in-bounds, ≥ 4 m from cover). Ideal:
   `ArenaPvP.get_spawn_points() -> Array[Vector3]`.
6. **UI:** render the kill feed from the `kill_feed` signal;
   match-end screen from `get_standings()` + `match_ended`;
   PLAY AGAIN → `play_again()`; MENU → `quit_to_home()`.
   The existing MenuController results screen shows only the local
   player's kills — the UI stream should extend it to the standings
   (winner + each player's kills/deaths).

## Verified

- GUT: new `test/test_match_controller.gd` (20 tests) + existing
  suite — see report for the final count.
- Headless probe: `godot --headless -s
  tools/probe_match_cycle.gd --path .` — full cycle log
  (start → kill → death → respawn → score → win → standings →
  play again → home). See report for the log.

## NOT verified (lead / QA)

- Live-game wiring: the controller is not yet wired into `main.gd`
  (not a Play file), so no APK / phone run proves the rules inside
  the real match yet. The two `player_combat.gd` edits above
  (respawn delay, spawn protection) are unimplemented until the lead
  makes them.
- Bot kills of the player are attributed only once the
  `record_damage` line lands in `BotController._try_shoot`.
- Net replication of the snapshot is the Net stream's job; the
  snapshot round-trips in a unit test only.
