# Perf worst-case validation (perf-worstcase-dec22, 2026-12-22)

Base: main `968db30`. Sky branch `gs-sky-dec22` (`ea4d0ae`) deliberately
NOT included — this measures the shipped-main scene, not the sky change.

## ⚠️ NOT a device. Read this first

Every number below is from this shared VM (4 cores, load average peaked
~15 during the runs — other swarm work was running). Two renderers:

- **Headless** = Godot dummy renderer. No GPU draw at all (draw calls /
  primitives read 0). It measures CPU: bot brains, movement/combat sim,
  physics, HUD/perf_probe `_process`, CPU particles, audio logic.
- **xvfb/llvmpipe** = Mesa software OpenGL on the same contended CPU.
  Real draw calls/primitives, but rasterisation is CPU software GL —
  roughly two orders of magnitude slower than any phone GPU.

Neither is phone FPS, neither predicts phone FPS. They prove the
worst-case scene runs, what it contains, and rank CPU/GPU load on this
box only. The real verdict needs a 2019-class device (proposal below).

## Scenario (`tools/perf_worstcase_bench.tscn`)

Real `main.tscn`, actual Container Yard map, Training FFA at the
20-bot cap (`MAX_BOTS`), bots forced HARD, clustered in a centre-lane
grid facing map centre (respawns re-placed) so all 20 stay
rendered/perceiving/fighting instead of culled at far spawns. Staggered
slide maneuvers through the bots' own maneuver pipeline every 0.45 s
sim. Local player driven through the InputFrame seam on a 4.4 s cycle:
sprint-strafe → slide tap → walk-strafe aimed fire (sprint lowers the
gun, so fire is its own phase, like a real player) → sprint. HUD +
killfeed/hitmarker path + `perf_probe` overlay visible the whole
sample (visible-frame fraction 1.0 in every run); player health
harness-refilled so the HUD path cannot die out. Adaptive quality OFF,
graphics fixed per run, 1280×720, vsync off. Warmup gates on wall time
AND sim time AND full 20-bot lobby (bots spawn 1/frame — wall-only
warmup samples a half-empty lobby on a slow renderer). Sample = 65 s
wall each run. Every load claim below is counted in the sample window
and written to the JSON in `out/perf/` — no assumed load.

### Prerequisite that bit us: import cache

A clean worktree has no `.godot/imported/`; gun `.tres` resources then
fail on their audio ext_resources, `current_gun()` is Nil, and script
errors abort bot/player ticks (bots frozen mid-air, zero shots, ~46k
script errors in one 10 s smoke). Fix is the documented `build_apk.sh`
dance: move tracked `.blend` files aside (they abort headless import),
`godot --headless --import`, restore. After import: 1 script error per
run (pre-existing on main: `camo_by_kind` assignment on CodVmVariant in
`main.gd:469` `_apply_loadout` — flagged, not fixed here).

## Results (65 s samples, shared VM — absolutes are lower bounds)

| Run | Renderer | Gfx | Avg FPS | Frame ms mean/p50/p95/p99 | 1% low |
|---|---|---|---|---|---|
| headless-high-65s | dummy (CPU only) | High | 21.15 (1375 fr) | 47.3 / 42.5 / 102.8 / 158.7 | 5.62 fps (177.9 ms) |
| headless-high-65s-r2 | dummy (CPU only) | High | 9.43 (624 fr) | 106.0 / 57.7 / 199.1 / 375.0 | 0.44 fps (2251 ms, one 5.9 s stall) |
| xvfb-low-65s | llvmpipe SW GL | Low (scale 0.50) | 2.24 (147 fr) | 446.3 / 404.1 / 799.5 / 993.0 | 0.91 fps (1099 ms) |

Run-to-run spread (21.2 vs 9.4 fps headless, identical scene) is VM
contention, not the game: load average hit ~15 on 4 cores. Quote the
range, never a single run. Smoke checks (8 s, same scene): llvmpipe
Low 2.27 fps, llvmpipe High 0.97 fps — High on software GL is ~1 fps,
which is why the long xvfb run is Low.

CPU split (headless r1): process mean 40.5 ms, physics mean 38.7 ms —
the sim/brain side is the frame, not rendering bookkeeping. On
llvmpipe Low: process 415.8 ms vs physics 43.9 ms — software
rasterisation dominates, as expected.

Draw load (llvmpipe Low, real GL): draw calls mean 289 (p95 356),
primitives mean 391k (p95 451k), video memory 678 MB, nodes ~3063.
Node count is flat across the sample (3063 at 0 s and 65 s, 5 s
series in r2 JSON) — no node leak in the worst case; top classes
MeshInstance3D 786, Node3D 566, CollisionShape3D 397, hitbox.gd 308.

## Load proof (counted in-sample, headless r1 / xvfb Low)

- Bots alive: 20.0 mean, min 20, max 20 both runs.
- Bot shots 397 / 73; player shots 106 / 18, hits 30 / 10,
  hitmarker events 30 / 10.
- Slide: max 7 bots sliding simultaneously both runs; slide bot-frames
  3368 / 480; maneuver delta slide 339 + slide_yy_shoot 99 + knife 84
  (r1). Player slide frames 114 / 36, player speed max 7.19 m/s.
- Sprint: max 10 / 11 bots >4.8 m/s simultaneously; bot speed max
  10.13 / 9.44 m/s.
- Particles: emitting CPUParticles3D nodes max 10, mean ~6 (1 Hz
  census); visible tracers max 6.
- Engaged bot-frames 27434 / 2926 (of 27500 / 2940 bot-frames — bots
  are engaged essentially the whole sample).
- Killfeed entries: **0 in every run**, despite DEAD-state bot-frames
  (288 in r1) and 30 player hits. Either deaths here are
  downed/bleed-out without the kill-feed path, or the feed only pushes
  on attributed kills this scenario doesn't produce. HUD + hitmarkers
  are proven live; killfeed under load is NOT proven — flagged.
- perf_probe visible 100% of sample frames; final overlay text is in
  each JSON (`perf_probe_text`), e.g. xvfb Low: "FPS: 2, Frame:
  382.0 ms, Physics: 66.9 ms, Draw calls: 203, Primitives: 264974,
  Nodes: 3063, Video memory: 678 MB, tier LOW scale 0.50".

## What this does and doesn't prove

Proves: full-lobby worst case (20 HARD bots sliding/sprinting/firing
+ particles + HUD + perf_probe on the actual map) runs end-to-end for
65 s+ with no crash, no node leak, ~289 draw calls / ~391k primitives
at Low, and CPU sim is the dominant cost on this box.

Doesn't prove: anything about a phone. llvmpipe rasterisation and a
contended 4-core VM share nothing with a 2019 Mali/Adreno tile GPU +
big.LITTLE CPU. Patrick's phone read 12–15 FPS on 2026-12-19
(`perf_probe.gd` header) in normal play — worst-case 20-bot on that
class of device is still unmeasured.

## Proposal: real 2019-device run

Target floor per `docs/opt-renderer-texture-audit.md`: ARM64, min SDK
26, GLES3 Compatibility, ~4 GB RAM. A representative 2019 low-end
device: Snapdragon 665 / Helio G70 class, Adreno 610 / Mali-G52,
4 GB RAM, 720p/1080p panel (e.g. Redmi Note 8 / Galaxy A50 class).
Patrick's own phone is the first choice if it's in that class — it's
the device that read 12–15 FPS.

Proposed date: **Wednesday 2026-12-23** if Patrick has the phone in
hand (he's often on a friend's phone — if not, **Sunday 2026-12-27**,
after the EdgeOps $99 week ends, or **Tuesday 2026-12-29** at the
latest so the verdict lands before the Jan 1 money goal review).
Needs one APK build on Patrick's order (no build made here), then:

1. Training FFA, bot count 20, Container Yard, graphics Low with
   adaptive ON (the shipped floor config), perf overlay ON.
2. 60 s+ in the centre lanes fighting (sprint/slide/fire), screen
   record or read the overlay: FPS, avg/worst ms, Frame vs Physics,
   draw calls, primitives, tier/scale line.
3. Repeat at Medium if Low holds ≥30 fps; note thermal state after
   5 min (2019 SoCs throttle — a cold 60 s number flatters it).
4. Pass bar to agree before the run: e.g. Low ≥30 fps avg and 1% low
   ≥20 fps in the 20-bot worst case, or bot cap/tier changes follow.

## Reproduce

```sh
# once per clean worktree: move *.blend aside, then
$GODOT --headless --import --path .   # restore blends after
$GODOT --headless --path . --resolution 1280x720 \
  res://tools/perf_worstcase_bench.tscn -- \
  --label=headless-high-65s --graphics=2 --bots=20 \
  --warmup=12 --warmup-sim=10 --seconds=65
xvfb-run -a --server-args="-screen 0 1280x720x24" \
  $GODOT --path . --resolution 1280x720 \
  res://tools/perf_worstcase_bench.tscn -- \
  --label=xvfb-low-65s --graphics=0 --bots=20 \
  --warmup=20 --warmup-sim=10 --seconds=65
```

Note: running the game rewrites `project.godot` (key reorder, drops
the anisotropic/occlusion lines into a mangled comment). Always
`git checkout -- project.godot` after a bench run; never commit it.
