# perf-cpu-dec23 — CPU audit/fix (FPS8 flagship)

Branch `perf-cpu-dec23` from main `d8fe6fd`, sparse worktree
`~/workspace/try-hards-perf-cpu-dec23` (full checkout hit disk quota;
sparse = scripts/test/tools/addons/audio/assets-ui, no character/map
assets — full-scene bench and rig-dependent tests cannot run here).
Main-sync untouched. Headless counts only, NOT phone FPS.

## Audit findings (what was already throttled, what was not)

Already good: perception 10 Hz staggered + LOS cap 6 + chest-ray
20 Hz cache, nav repath 0.4 s/dest-moved, anim tree LOD 30/15 Hz +
off-screen far tier, effects pools sleep when idle + 30 Hz CPU
particles, minimap 15 Hz, objective sync 10 Hz, audio proximity
4 Hz, combat cancel-table signature cache.

Not throttled / wasteful:
1. **Physics catch-up 3 steps/frame** — at 8 fps every rendered
   frame paid 3x (movement+combat+brain+anim-drive) per body:
   the death spiral. 20 bots measured process 30 ms/physics 37 ms.
2. **Bot brain 60 Hz at ≤6 bots** (the default 4-bot match), and
   the phase stagger was erased on first think (`_think_left`
   reset), so bots spawned 12 ticks apart thought on the same
   tick in one spike.
3. **Anim drive 60 Hz for mid/far bots** whose trees advance at
   30/15 Hz: full `_apply_locomotion` (~15 guarded tree sets +
   IK policy + additive tick) per physics tick.
4. **`_crouch_points()`/`_prone_points()` rebuilt every drive
   tick** of every character (array + string ops +
   `has_animation` searches), standing or not.
5. **`_set_guarded` did `anim_tree.get(param)`** (string-path
   traversal) ~15x/character/tick to avoid a set.
6. **HUD context scans every frame**: revive candidate group
   scan + pickup list (3 group scans + sort + dictionaries) +
   weapon-pickup group scan; armour/equipment label text writes
   (layout) and vignette/desat writes every frame.
7. **Audio `_process` whole match** rewriting all duck bus gains,
   reverb wet and music layer volumes every frame at steady
   state; `music_layer_db` allocated an array per call.
8. **Combat**: `can_fire()` ActionCancel resolve (allocations)
   per tick while trigger held; `tick_flash_stun` rewrote
   multipliers + muffle cutoff (pow) every frame, flash or not.
9. **Main `_process`**: `DisplayServer.screen_get_refresh_rate()`
   every frame; bot stance/hitbox-active writes every tick;
   medic claim `keys()` alloc+scan per think.

Default bot count is 4 (menu stepper, persisted; 20 is opt-in
Training). No change: cutting the default would change the game,
not the cost per bot. Physics tick stays 60 Hz (movement/netcode
contract); only catch-up cap drops.

## Fixes

- `project.godot` + `main.gd`: `max_physics_steps_per_frame` 3→2.
  At 8 fps: 16 sim ticks/s rendered instead of 24 — slow-motion
  under load, frame budget recovers. Refresh-rate query cached
  at 1 Hz.
- `bot_controller.gd`: brain 30 Hz always, 20 Hz >12 bots
  (`think_interval_for`), phase-locked to spawner slot via own
  tick counter (manual-step safe); stance/hitbox writes on
  change only; medic claim tracked key, no `keys()` scan.
- `player_movement.gd`: LOD drive throttle — tier1 drive every
  2nd tick, tier2 every 4th, accumulated dt via manual-step seam
  (blends/timers keep real time), pose/state change drives
  immediately, owner tier0 untouched.
- `character_animation.gd`: crouch/prone point tables cached by
  (anim_player, library count); `_set_guarded` last-value cache
  (same 0.001 epsilon, first set always writes); `drive()` dt
  manual-step aware (`_phase_dt`).
- `touch_ui.gd`: revive/pickup context scans 10 Hz; label text,
  armour bar, vignettes, desaturation write on change only.
  Bars/pulses/look preview stay per-frame.
- `audio_manager.gd`: duck/reverb/music writes change-only
  (cache invalidated when stages are (re)ensured);
  `music_layer_db` no array alloc.
- `player_combat.gd`: `can_fire` resolve cached by action
  signature (timers/ammo still live); flash/stun writes
  change-only.

## Bench (tools/perf_cpu_dec23_bench.tscn, bare bots, manual ticks)

Deterministic counts, VM timing noisy (shared box, other agents):

| metric | before | after |
|---|---|---|
| thinks/bot/s @4 bots | 60.0 | 30.0 |
| thinks/bot/s @20 bots | 20.0 | 20.0 (unchanged) |
| LOS/cover rays, 600 ticks @4 | 1605 | 1230 |
| anim point-table µs/call | 10.8–20.3 | 1.9–2.1 |
| max simultaneous thinks (4 bots) | 4 (synchronised) | 2 |
| far-tier drive calls/40 ticks | 40 | 11 |
| HUD context scans/60 frames | 60 | 9 |

Bot tick wall time on this VM did not rank reliably between runs
(4 bots 1.63–1.98 ms/tick before, 2.00–2.87 after; 20 bots
6.34–10.35 before, 8.04–10.82 after) — counts above are the
evidence; phone/flagship FPS is Patrick's playtest.

## Tests

- New `test/test_perf_cpu_dec23.gd`: 9/9 pass (cap=2, brain
  rates, thinks halved + phase spread, point-table cache,
  guarded-set cache, drive throttle, can_fire cache, HUD 10 Hz,
  audio change-only).
- Related suites in sparse worktree: batch1 (perf-dec22, bot
  step5/engagement/maneuvers, lod/nav/perception, opt-draw,
  action-cancel + new) 64 pass / 9 fail; batch2 (phase4/5/6,
  hud flagship, bot-count selector, perf profiles) 56 pass /
  10 fail. **Identical failing sets before and after** (verified
  by stash A/B on batch2; batch1 failures are sparse-asset:
  navmesh/outfit/merged-arena/rig, plus bot-RPM which fails
  identically on unmodified main here — reload gap at shot 14,
  184 vs 185 frames). Full-asset worktree must re-run these
  before merge.

## Risks / not done

- Brain 30 Hz: bot aim/fire decisions update at 33 ms instead of
  16 ms; movement/combat/fire cadence unchanged (RPM probe:
  shot frames identical ±1). Watch bot feel in playtest.
- Catch-up cap 2: heavier slow-motion in hitches; input look
  preview is render-rate, unaffected.
- Drive throttle: mid/far blend params update at pose rate;
  OneShot entry via pose/state change is immediate, but a
  same-pose transient (e.g. land) can wait ≤3 ticks at far tier.
- Not touched (other lanes / needs device): GPU fill, textures,
  draw calls, SubViewport, skeleton modifier cost at tier0,
  AnimationTree evaluation itself, physics broadphase.
