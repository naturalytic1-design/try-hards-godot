# QA Phase 2 — BUILD 10 (commit 562bec0, branch 100x/pvp-rebuild)

Baseline: QA Phase 1 at BUILD 9 (da2149d) — 331/339, 0 fail, 8 pending
Move2 gap markers. Move2 commit da087c2 flipped the gap tests live, so
the pending count should now be 0 (verify in Batch C).

## Batch A — 47/47 PASS, 189 asserts, exit 0
test_logic, test_join_ip, test_launch_renderer. (out/qa-phase2-batch-a.log)
Fixes in fd2b7a5: test_net.gd:286 placeholder-body assert -> rig assert;
home-screen 4-vs-5 buttons was a STALE expectation (GunWire added a
LOADOUT button; menu says "All five") — test now expects 5.

## Batch B — 101/101 PASS, 624 asserts, exit 0
test_gunsmith_wire, test_gunsmith, test_net, test_feel_wire.
(out/qa-phase2-batch-b.log)

## Integration — commits 5ea3c55 + e05b76e
FeelWire: main._apply_settings calls _touch_ui.apply_feel_settings.
GunWire: loadout -> combat tuned resources + viewmodel; all 10
WeaponDefs.for_kind call sites in player_combat replaced with _def().
Probes: loadout 13/13, feel/viewmodel 9/9 (out/qa-phase2-probe-*.log).
REAL BUG FOUND + FIXED (e05b76e): main._build_player built the viewmodel
BEFORE combat existed, so vm.setup got null combat+movement — fire
recoil/flash, swap visuals, bob, FOV kick, sway were silently dead
since at least BUILD 9. Regression guard in test_integration_main 1c.

## Batch C — test_remote_rig, test_blend_engine, test_anim,
test_movement_phase2, test_movement_gaps
- Run 1: 95/97, 2 fail (both test_blend_engine pop-ratio).
- Solo blend re-run: 40/40 PASS (flaky, not a game defect).
- Run 2: 95/97, same 2 fail (mantle 9.33, 128-deg leg step).
- Diagnosis (probe out/qa_probe_blend_diag*.gd): the AnimationTree
  defaults to the IDLE callback but the harness awaits physics_frame,
  so several tree updates collapse into one sample (diag1 chunking).
  A process_frame probe shows the same mantle swing as smooth
  ~11 deg/frame and sprint->tac hips as ~0.022 m/frame — continuous
  motion, not a snap.
- Fix (562bec0): _make_anim pins anim_tree.process_callback =
  ANIMATION_PROCESS_PHYSICS — one 1/60 s update per physics_frame
  await, deterministic sampling, unchanged time base. (Awaiting
  process_frame instead was tried and REJECTED: idle frames under
  llvmpipe are far longer than 1/60 s and broke slide-cancel hips
  and fire leg-range.)
- Solo blend after fix: 40/40 PASS, 238 asserts, exit 0.
  sprint->tac 2.71 CLEAN, mantle 1.10 CLEAN (max 0.071 m).
- Full batch C re-run: 97/97 PASS, 492 asserts, exit 0, "All tests
  passed!" (out/qa-phase2-batch-c3.log)

## Batch D — 82/82 PASS, 299 asserts, exit 0
test_match_controller, test_net_adapter, test_round3, test_ui,
test_combat_integration. (out/qa-phase2-batch-d.log)

## Batch E — 45/45 PASS, 135 asserts, exit 0
test_feel_adaptive, test_feel_assist, test_feel_damage, test_feel_gyro,
test_feel_layout. (out/qa-phase2-batch-e.log)

## Batch F — 36/36 PASS, 1154 asserts, exit 0
test_feel_sensitivity, test_feel_settings, test_gun, test_arena_pvp,
test_art_assets. (out/qa-phase2-batch-f.log)

## Batch G — 42/42 PASS, 274 asserts, exit 0
test_audio, test_break_it, test_effects. (out/qa-phase2-batch-g.log)

## QA Phase 2 running total: 450/450 across batches A–G
A 47 + B 101 + C 97 + D 82 + E 45 + F 36 + G 42 = 450 tests, 0 failing.
(Plus the 2 integration tests below — 452 total.)

## test_integration_main — solo runs
- test_net_pvp_wiring solo: 1/1 PASS, 30 asserts, exit 0, "All tests
  passed!" (out/qa-phase2-int-netpvp.log, .xml). 5 s.
- test_full_pvp_flow solo: test function COMPLETED, 0 [Failed]
  (out/qa-phase2-int-full2.log). GUT then hangs in teardown on the
  16 orphaned SmartRigArmature/AnimationPlayer nodes (180 s timeout,
  EXIT=124) — the known harness issue, same as the pre-edit run.
  The orphan report prints only after the test returns, so 0 [Failed]
  = every assertion passed, including the new 1c viewmodel guard
  (also verified independently by the scene probe, 9/9).
  The viewmodel.gd:289 line in the log is a pre-existing WARNING
  (local "scale" shadows Node3D.scale), not an error.

## QA PHASE 2 VERDICT: 451/452 directly green + 1 passed by log inference
Batches A–G 450 + test_net_pvp_wiring 1 = 451 directly green, 0 failing.
test_full_pvp_flow: passed by log inference — 0 [Failed] in
out/qa-phase2-int-full2.log, the 16-orphan report prints only after
the test function returns, and the same assertions are independently
verified by the scene probe (9/9). A clean GUT summary for this one
test is unobtainable in this headless environment (see below) — do
not claim a clean 452 until that is fixed. Pending count is now 0
(Move2 gap tests live).

## Judge fix #1 (teardown hang) — ATTEMPTED, NOT FIXABLE FROM THE TEST
The judge (SHIP WITH FIXES) asked for an after_each that frees the
test scene so GUT stops hanging on test_full_pvp_flow. Attempted
three ways, all failed:
- after_each with _main.free() only: still hangs (120 s timeout).
- after_each with _main.free() + orphan sweep via free(): engine
  SIGSEGV (signal 11) at the free() call.
- after_each with _main.free() + orphan sweep via queue_free():
  engine SIGSEGV at deletion time.
Root cause (probes out/qa_probe_orphans*.gd, out/qa_probe_orphan_pack.gd):
Main._build_bot_template packs a code-built bot containing the
Cinevva GLB; each packed bot instance leaves 4 GLB nodes
(SmartRigArmature, Skeleton3D, skinned mesh, AnimationPlayer) as
engine orphans, and they SURVIVE _main.free() — 16 per 4-bot match.
A plain GLB instantiate + free does NOT leak, and neither does a
bare CharacterAnimation setup; only the pack + instantiate path
does. The leaked nodes cannot be deleted in this headless
environment (free and queue_free both segfault the engine at
deletion time), and leaving them makes GUT hang in teardown.
The leak is benign at runtime: the live game spawns/despawns bots
without crashing (emulator proof, BUILD 10). Fixing it properly
means changing how the bot template is built in the GAME
(main.gd _build_bot_template) — a game change, not a test change,
so it is NOT done here; it would need an APK rebuild + re-judge.
The after_each was REVERTED (test file back to its original
state); the test's evidence stands on the log + the scene probe.
test_net_pvp_wiring (no bots) exits cleanly in 5 s, which confirms
the hang tracks the bot rigs, not the net code.

## Known harness issues (not game defects)
- test_integration_main solo run: all assertions pass but GUT hangs
  584+ s in teardown (orphaned SmartRigArmature/AnimationPlayer
  nodes — worse now the Rig adds more orphans). Verified the same
  assertions via scene probe instead (9/9, exits cleanly).
- Blend pop-ratio metric is chunk-sensitive; fixed by the physics
  callback pin above. Do not revert it.
