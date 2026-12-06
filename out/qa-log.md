# QA LOG — Try Hards Godot 4 PvP rebuild (branch `100x/pvp-rebuild`)

QA stream. Blunt record of what actually works vs what does not.
Evidence logs live in `out/qa-*.log`. `out/` is not committed.

## BUILD 8 BASELINE — clean HEAD b75156a (2026-12-05 ~21:41 WAT)

- **GUT: 55/55 PASS, 255 asserts.** (3 scripts: test_logic, test_round3 + dummy.)
- **Headless demo** (`--demo --quit-secs 15 --tick`, no `-d`): Main ready,
  arena built, player at (0, 1.2, 27), 4 bots spawned, fps 63–87, 0 script
  errors EXCEPT the screenshot path (see below). `--quit-secs` works.
  - `out/qa-demo8-nodbg.log` (run killed by `timeout 60` only because the
    first `-d` run hung at the debugger prompt — see defect Q-01).
- **Defect Q-01 (PRE-EXISTING, baseline): headless `--shot` crashes.**
  `_save_screenshot()` (scripts/main.gd:279–281) calls
  `get_viewport().get_texture().get_image()` with no null guard. Under
  `--headless` the dummy renderer returns a null texture →
  `ERROR: Parameter "t" is null` + `SCRIPT ERROR: Cannot call method
  'save_png' on a null value`. With `-d` the debugger breaks and the
  process hangs forever (`--quit-secs` never fires); without `-d` it
  prints the error and continues. Also note: the demo auto-screenshots
  at t=2.0 (`_demo_shot`, main.gd:246–248) even WITHOUT `--shot`, so EVERY
  headless demo run hits this error once. Headed runs are unaffected
  (real viewport texture). Fix: null-guard the texture / skip screenshot
  when `DisplayServer.get_name() == "headless"`.
  - Baseline run 1 (clean tree) had EXACTLY this 1 script error; nothing else.
- **Standing gap (pre-existing, NOT new): demo never lands a kill.**
  Baseline comment in main.gd (Review F6) already admits runs ended
  KILLS 0; the F6 aim-at-nearest-bot fix did not change it in a live run:
  12 s demo, ammo 30→12 (~18 rounds fired at a stationary bot ~22 m
  away), kills stayed 0. Needs a fix + a live-run kill proof, not a unit
  test. (Bots correctly hold position until the player advances.)

## CURRENT TREE — all streams' in-progress landings (2026-12-05 ~21:52 WAT)

Working tree vs HEAD b75156a (uncommitted, mid-landing):
- Modified: scripts/menu_controller.gd, settings.gd, settings_panel.gd,
  touch_ui.gd, viewmodel.gd, character_animation.gd (+374/−15),
  test/test_logic.gd.
- New (untracked): scripts/ui_kit.gd, kill_feed.gd, join_ui.gd,
  lobby_ui.gd, match_end_ui.gd, net_manager.gd, player_sync.gd,
  match_controller.gd, arena_pvp.gd (+ .uid files),
  test/test_anim.gd, test_arena_pvp.gd, test_gun.gd,
  test_match_controller.gd, test_net.gd, test_ui.gd,
  docs/ui-integration.md, SOURCES.md, INTEGRATION-play.md.

### GUT: 101/124 PASS, 23 FAILING — SUITE IS RED
`out/qa-gut-current.log` (84 s under contention — 7 streams run Godot
concurrently on 1.5 shared CPUs; expect slow runs until landings settle).
124 tests, 101 passing, 1298/1343 asserts. 23 failures:

| File | Fails | Root cause (verified) |
|---|---|---|
| test_anim.gd | 7 | Anim `_build_tree` dies — see D-01/D-02 |
| test_arena_pvp.gd | 2 | Map: floor-height grid holes + north wall blocks walk (z −13.3, expected < −20) |
| test_gun.gd | 1 | draw anim does not start dipped low |
| test_logic.gd | 2 | `test_combat_stats_and_results_row` unexpected errors; `test_mantle_clip_resolves_from_extra_library` — tree root null (D-01) |
| test_net.gd | 11 | ALL net tests — see D-03 |
| test_anim.gd::test_match_end_no_kills_names_nobody | 1 | unexpected errors (needs triage once tree builds) |

- test_match_controller.gd did NOT load during this GUT run: parse error
  `Could not resolve external class member "get_name"` at line 188
  (`mc.get_player_name("bot-1")`). Its tests are NOT in the 124 count.
  NOTE: `godot --check-only` on both match_controller.gd and
  test_match_controller.gd passes NOW (exit 0) — the failure was likely a
  stale global class cache / race with concurrent landings (the cache
  rebuilt 21:49, mid-run). Re-run GUT once landings settle to confirm.
- Mid-run transient (21:44–21:49): menu_controller/touch_ui/settings_panel
  referenced MatchEndUI/LobbyUI/JoinUI/TryHardsUiKit/KillFeed BEFORE the
  class cache knew the new files → ~38 parse errors, main.gd `_ready`
  aborted at line 75 (`MenuController.new()`), menu never built, demo
  never auto-played, `--quit-secs` timer never created (run had to be
  killed by timeout). RESOLVED by cache rebuild — do NOT treat as a live
  defect, but it proves landings must be verified AFTER the cache/import
  settles, not mid-write.

### Headless demo on current tree: 8 SCRIPT ERRORS in 12 s
`out/qa-demo8b.log` (`--demo --quit-secs 12 --tick`, exit 0, quit worked).
Main ready prints; demo auto-plays and fires (ammo 30→12). Kills still 0.
Bots hold position (expected). fps ~40 headless (dummy renderer — not a
device-perf signal). Errors:

- **D-01 (Anim, BLOCKER): `anim_player.add_animation()` does not exist
  in Godot 4.7.2.** scripts/character_animation.gd:520, in `_build_tree`:
  `anim_player.add_animation("DeadTrimmed", trimmed)`. Verified against
  the binary with a minimal script: `AnimationPlayer.has_method(
  "add_animation")` → **false**. (Godot 4 keeps animations in
  AnimationLibrary; the call must go through the library, e.g.
  `anim_player.get_animation_library("").add_animation(...)` or the
  library the clip came from.) Consequence: `_build_tree` aborts before
  the Life state machine is installed → `anim_tree` has no playback →
  TICK reads `tree=no-playback`, `current_blend()` errors every tick,
  death never travels to Dead, blend/step-rate/crouch/remote-drive tests
  all fail. This single call is the root cause of the 7 test_anim
  failures + 1 test_logic failure.
- **D-02 (Anim): `current_blend()` float(null).**
  scripts/character_animation.gd:875: `float(anim_tree.get(P_BLEND))`
  with P_BLEND = `parameters/Alive/Locomotion/blend_position`. Once the
  tree is not built (D-01) the parameter path returns null →
  `SCRIPT ERROR: Nonexistent 'float' constructor`, once per TICK
  (5× in the 12 s run). Fix with D-01 and/or a null guard.
- **Q-01 (again):** 1× `save_png` null (headless screenshot, pre-existing).
- **D-03 (Net, BLOCKER): `PacketPeerUDP.listen()` does not exist in
  Godot 4.7.2.** scripts/net_manager.gd:573, `_start_discovery_responder`:
  `udp.listen(DISCOVERY_PORT)`. Engine error verbatim in the GUT log:
  `Invalid call. Nonexistent function 'listen' in base 'PacketPeerUDP'`.
  (Godot 4 UDP listens via `bind()`.) `host_match()` calls this, so
  EVERY host path errors → all 11 test_net failures are "Unexpected
  Errors" from this one call. Also `local_peer_id()` (net_manager.gd:186)
  calls `multiplayer.get_unique_id()` with no peer assigned → engine
  error in the disconnect tests; guard it once hosting is fixed.
- **D-04 (Map):** arena_pvp floor grid reads 2.4/2.9/3.6 m where 0.0
  expected (platforms/walls counted as floor?) and the north edge blocks
  the player at z=−13.3 (expected walk past −20). Map stream to triage
  (test_arena_pvp.gd).
- **D-05 (Gun):** draw animation does not start with the gun dipped low
  (test_gun.gd::test_draw_anim_rises_into_frame).

### Emulator / LAN test: NOT RUN on this tree
No APK was built from the current (red) tree and no emulator session was
started. Building/installing a build whose anim tree fails to build and
whose net host path errors on every call would only re-prove the red
state. The two-instance LAN test is BLOCKED on D-03 (host cannot start
cleanly) and on a green GUT suite. It will run once the tree is green:
host on instance 1, join from instance 2, verify discovery + mutual
movement + a kill (score +1, kill feed, victim respawn), with video.
Previous emulator evidence (BUILD 8 and earlier) lives in out/emu* from
prior QA passes and is NOT re-claimed here.

## What QA needs from the lead
1. Anim: fix D-01 (add_animation → library call) + D-02 null guard.
2. Net: fix D-03 (listen → bind) + guard local_peer_id with no peer.
3. Map: triage D-04. Gun: triage D-05.
4. Fix Q-01 headless screenshot null guard (main.gd:279–281) so headless
   verification is 0-error.
5. Demo-kill gap: prove a kill in a live headless run, not just a unit test.
6. Re-run GUT after the fixes + a cache settle; target back to green
   (124+ tests, 0 failing, test_match_controller included).
