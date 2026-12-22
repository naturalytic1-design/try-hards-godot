# CPU perf wave (perf-cpu-dec22, 2026-12-22)

Base: main `08790e5` (includes `d9388ae` + the merged worst-case
bench). No UI or map-visual files touched. Files: `bot_controller`,
`world_model`, `character_animation`, `effects_manager`,
`player_combat`, `player_movement`, `cod_vm_variant` (crosshair
lookup throttle only) + `test/test_perf_cpu_dec22.gd`.

Already in place before this wave (audited, not redone): brain
stagger (30/20 Hz above 6/12 bots), perception phase stagger +
nearest-6 LOS cap + chest-ray 20 Hz cache, distance anim LOD
(30/15 Hz, 20/10 on Low), pooled/budgeted CPUParticles with idle
process-off, tracer pool, hitbox shared shapes + guarded stance.

## Changes

Bots / perception
- Perception sweep selection: was a fresh ranked array + [dist,id]
  sub-arrays + `sort_custom` lambda + `los_ids` Dictionary allocated
  on every sweep of every bot (20 bots, ~0.1-0.3 s cadence). Now
  partial insertion into reused scratch arrays, pick flag on the
  opponent entry. Same nearest-6 + player-always semantics (tested).
- Vision cone: `acos` + `rad_to_deg` per opponent per sweep ->
  dot >= cos(55 deg). Identical boundary (tested at 54/56 deg).
- Bot `_process` (spawn bind-pose hide) now `set_process(false)`
  after the 2 hide frames instead of a callback for the bot's life.
- Medic claim release skips `keys()` allocation when empty.

Animation LOD / update culling
- Off-screen culling: the staggered (every-6th-frame) LOD check now
  also frustum-tests the body (sphere, 1.2 m margin). Off-screen
  bots drop to far pose rate whatever their distance; re-entering
  view recomputes from distance with no hysteresis pin. Shadow
  casting + TPS gun keep an exemption while off-screen-forced (the
  unseen body's sun shadow may fall in view); distance-far still
  drops both. Measured: 15 pose ticks/s off-screen vs 60 full
  (unit test, High tier; Low far rate is 10 Hz).
- LOS rays reuse one `PhysicsRayQueryParameters3D` + exclude array
  per WorldModel (was `create()` + typed array per ray).
- Grip-offset pump caches hand/spine/pelvis bone indices (was 2-3
  `find_bone` name scans per pose pump per bot); finger curl caches
  side/group/joint per bone (was string derivation per finger per
  pump).

Particles (Compatibility-safe, all CPUParticles3D as before)
- All six particle pools `fixed_fps = 30`: CPU particle sim steps
  halved (spark/death/smoke/cloud/flash-burst/footstep).
- Pool activate/deactivate cache descendant lists (weakref-guarded):
  was `find_children()` allocation + subtree scan on every
  spawn/retire, i.e. every shot/hit/footstep.
- Decal/blood retire scan throttled to 4 Hz accumulated (56 slots
  scanned per frame -> per 0.25 s; expiry <=0.25 s late on 6-12 s
  decals). `_any_live()` no longer allocates an array-of-arrays per
  frame, and now includes blood timers (previously omitted: the
  manager could sleep with blood decals live and never retire them
  until the next spawn).

Hot-path `_process` / get_node audit
- `PlayerCombat._update_sprint_lowered` ran `_active_actions()` +
  ActionCancel `resolve()` (arrays/strings/dictionaries) every
  `_process` of every combatant (21 in a full lobby), even idle.
  Now signature-cached (movement state/pose, weapon state, flags);
  unchanged signature = zero table evaluations (probe counter +
  test), any change re-runs the same frame.
- `PlayerMovement.apply_damage` caches the combat child (was
  `get_node_or_null` + child scan per damage event).
- Effects flesh-hit nudge caches the `character_anim` group list
  for 250 ms (was `get_nodes_in_group` alloc+scan per flesh hit).
- Viewmodel crosshair `find_child` retry throttled to 1 Hz (was a
  whole-tree scan every frame until found).

## Measurement (headless VM, NOT a phone)

`tools/perf_worstcase_bench.tscn`, 20 HARD bots, graphics Low,
30 s sample, dummy renderer (CPU only). Shared VM under swarm load
(load average 8-11 on 4 cores during both runs), so absolutes are
contention, not game cost — the same warning as
`docs/perf-worstcase-dec22.md`, whose identical-scene runs spread
21.2 vs 9.4 fps. Numbers are reported for the record, not as a
before/after claim:

| Run | Avg FPS | Frame mean/p50/p95 ms | Process mean | Physics mean | Nodes |
|---|---|---|---|---|---|
| before (`cpu-before2`) | 6.07 | 164.8 / 164.5 / 281.5 | 64.9 ms | 90.7 ms | 3018 |
| after (`cpu-after`) | 3.60 | 278.1 / 264.9 / 503.3 | 85.0 ms | 148.2 ms | 3019 |
| after repeat (`cpu-after2`) | 3.97 | 252.2 / 212.9 / 528.6 | 88.6 ms | 146.1 ms | 3018 |

Load proof both runs: 20/20 bots alive, bot shots 74 before /
46 after, engaged bot-frames 3660 / 2180, emitting CPU particle
nodes mean 6.2 / 5.6 (1 Hz census), 2 script errors each
(pre-existing `reverb_bus_enable` in arena + 1 other; not from
this wave). The after run was slower on this contended box; with
run-to-run spread this large the bench cannot resolve this wave's
effect either way. The deterministic evidence is the counted work
removed: pose ticks 60->15/s per off-screen bot, particle sim
steps halved, zero cancel-table evaluations on unchanged frames,
zero per-sweep/per-ray/per-spawn allocations in the paths above.

First bench attempt (`cpu-before`) is discarded: the clean
worktree had no import cache, gun resources failed, 56k script
errors, bots never engaged. Cache was then completed (borrowed
from a sibling worktree at the same base after two import timeouts
under load) and both kept runs use it.

## Tests

- New `test/test_perf_cpu_dec22.gd`: 8 tests / 88 asserts, all pass
  (perception pick set + cone boundary, spawn-hide process off,
  off-screen tier + tick counts, particle fixed_fps, descendant
  cache identity, decal throttle + blood liveness, cancel-cache).
- Relevant existing suites (effects, perf LOD/nav/perception, opt
  draw/CPU, action-cancel, bot engagement, hit-feedback character,
  oneshot priority, BO6 feel): 70/78 pass. The 8 failures
  (merged-body visible, arena 14 draws > 12, reverb script errors)
  reproduce identically on unmodified base — pre-existing, not
  this wave (verified by stash + rerun).

Phone verdict still needs a 2019-class device run (see
`docs/perf-worstcase-dec22.md` proposal); nothing here is phone FPS.
