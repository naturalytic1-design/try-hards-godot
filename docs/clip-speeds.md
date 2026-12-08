# Clip ground speeds — measured from the GLBs

Measured 2026-12-03 with `tools/measure_clip_speeds.py` (pure stdlib, no
Godot). Every number below comes from that script's output on the real
GLB files — nothing is estimated by hand. Raw output:
`tools/clip-speeds.json` (all 60 clips, all fields) and
`tools/clip-speeds-table.md` (full table).

## Source verification

| File | MD5 | Expected | Clips |
|---|---|---|---|
| `assets/characters/character-cinevva-wz-adjusted.glb` | `0ae531c7a1cfc009ba74d70189796125` | matches | 44 |
| `assets/characters/character-mixamo-full16.glb` | `529bccadb6c4ae4eab7abe08f76e19b8` | matches | 16 |

Both MD5s match the task spec, and the copies in the Godot project match
the `rust-game` originals. All 60 clips have Hips + LeftFoot + RightFoot
tracks; no clip was unmeasurable for missing tracks.

## Headline finding: every locomotion clip is in-place — there is no root motion

The Hips node's net horizontal displacement over each clip is
**≤ 0.011 m/s for every steady locomotion clip** (worst case `walk`,
0.011 m/s). The Hips track only bobs in place; it never travels. So
method (a) — Hips displacement ÷ duration — is ~0 for all of them, by
construction, and **cannot** measure speed here. That is a finding about
the files, not a disagreement between methods: the speed has to come from
the feet (method (b)). The only clips with real Hips travel are
transitions and falls: `Climb Ledge` 0.323 m/s, `Crouch Enter`/`Crouch
Exit` 0.248 m/s (body lowering/rising), `Dead`/`death` 0.210–0.263 m/s
(body collapsing), `Climb Enter`/`Climb Exit` 0.138 m/s (body rising).

## Method (what the script does)

1. Parses each GLB's JSON + BIN chunks (stdlib only).
2. Samples the **global** transforms of Hips, LeftFoot, RightFoot at
   240 Hz by composing the node hierarchy
   (`SmartRigArmature → Hips → UpLeg → Leg → Foot`), lerping translation
   and nlerping rotation. Two details mattered and both are in the
   script's docstring:
   - the **whole leg chain's** tracks must be loaded — the thigh/shin
     rotations carry the swing; loading only the foot node's own tracks
     leaves the legs at rest pose and the feet barely move;
   - quaternion keys flip hemisphere between keyframes (q == −q), so the
     sign is corrected per interpolation interval.
3. Travel axis = dominant eigenvector of the foot-minus-Hips horizontal
   offsets (fore-aft for walks/runs, lateral for strafes).
4. **Step length** = mean over foot strikes of (projected offset of the
   striking foot − projected offset of the other foot). A strike is the
   instant a foot reaches its maximum forward offset relative to the
   hips (peak of the projected signal). The hips advance exactly that
   separation before the next strike, so the separation **is** one step.
   The foot's full swing range is larger (the planted foot keeps
   travelling backward past the next strike until toe-off), so range
   overestimates step length by ~10–20% on normal gaits — the range
   column is a secondary check, not the stride.
5. **Cadence** = strikes per second, cross-checked two independent ways:
   hips vertical-bob minima (one bob per step) and mean-crossings of
   `projL − projR` (each crossing is one step). On every steady
   locomotion clip the three estimators agree exactly (see table).
6. **Implied ground speed = step length × cadence.**

## Measured locomotion speeds (cinevva = the BlendSpace source)

| clip | source | dur (s) | step (m) | cadence (peaks / bob / cross, /s) | implied speed (m/s) | swing range (m) |
|---|---|---|---|---|---|---|
| Walking | cinevva | 1.000 | 0.601 | 2.00 / 2.00 / 2.00 | **1.20** | 0.740 |
| walk | full16 | 0.800 | 0.601 | 2.50 / 2.50 / 2.50 | **1.50** | 0.740 |
| Running | cinevva | 0.625 | 0.731 | 3.20 / 3.20 / 3.20 | **2.34** | 0.815 |
| run | full16 | 0.500 | 0.731 | 4.00 / 4.00 / 4.00 | **2.93** | 0.815 |
| Sprint | cinevva | 0.667 | 0.908 | 3.00 / 3.00 / 3.00 | **2.72** | 0.928 |
| sprint | full16 | 0.367 | 0.885 | 5.45 / 5.45 / 5.45 | **4.83** | 0.962 |
| RunFast | cinevva | 0.458 | 0.885 | 4.36 / 4.36 / 4.36 | **3.86** | 0.963 |
| strafe_left | full16 | 1.067 | 0.530 | 1.87 / 1.87 / 1.87 | **0.99** | 0.607 |
| strafe_right | full16 | 1.067 | 0.566 | 1.87 / 1.87 / 1.87 | **1.06** | 0.609 |
| Crouch Forward | cinevva | 2.000 | 0.497 | 1.00 / 1.00 / 1.00 | **0.50** | 0.661 |
| crouch_walk | full16 | 1.167 | 0.692 | 1.71 / 0.86 / 1.71 | **1.19** | 0.777 |
| Casual_Walk | cinevva | 4.167 | 0.418 | 1.44 / 1.44 / 1.44 | **0.60** | 0.585 |
| casual_walk | full16 | 3.333 | 0.418 | 1.80 / 1.80 / 1.80 | **0.75** | 0.585 |
| Walk Forward | cinevva | 1.333 | 0.525 | 1.50 / 1.50 / 1.50 | **0.79** | 0.550 |
| Walk Forward Left | cinevva | 1.333 | 0.527 | 1.50 / 1.50 / 1.50 | **0.79** | 0.560 |
| Walk Forward Right | cinevva | 1.333 | 0.422 | 1.50 / 1.50 / 1.50 | **0.63** | 0.561 |
| Walk Left | cinevva | 1.333 | 0.263 | 1.50 / 1.50 / 1.50 | **0.39** | 0.266 |
| Walk Right | cinevva | 1.333 | 0.268 | 1.50 / 1.50 / 1.50 | **0.40** | 0.268 |
| Crouch Backward | cinevva | 2.000 | 0.565 | 1.00 / 1.00 / 1.00 | **0.57** | 0.769 |
| Crouch Backward Left | cinevva | 2.000 | 0.497 | 1.00 / 1.00 / 1.00 | **0.50** | 0.742 |
| Crouch Backward Right | cinevva | 2.000 | 0.540 | 1.00 / 1.00 / 1.00 | **0.54** | 0.733 |
| Crouch Forward Left | cinevva | 2.000 | 0.483 | 1.00 / 1.00 / 1.00 | **0.48** | 0.483 |
| Crouch Forward Right | cinevva | 2.000 | 0.488 | 1.00 / 1.00 / 1.00 | **0.49** | 0.488 |
| Crouch Left | cinevva | 2.000 | 0.271 | 1.00 / 1.00 / 1.00 | 0.27 | 0.453 |
| Crouch Right | cinevva | 2.000 | 0.211 | 1.00 / 1.00 / 1.00 | 0.21 | 0.376 |

Transitional clips (not steady gaits — numbers for reference only):
`Sprint Enter` 1.37 m/s, `Slide Start` 1.80 m/s, `Slide Exit` 1.61 m/s
(see Flags).

## Why the two files disagree on the "same" motion

`Walking`/`walk`, `Running`/`run`, `RunFast`/`sprint` and
`Casual_Walk`/`casual_walk` are the **same keyframes at different
retimes** — identical key counts (25, 16, 12, 101 Hips-rotation keys)
and identical step lengths (0.601 / 0.731 / 0.885 / 0.418 m), but the
cinevva durations are exactly 25% longer (1.000 vs 0.800 s, 0.625 vs
0.500 s, 0.458 vs 0.367 s, 4.167 vs 3.333 s), so the cinevva speeds are
25% lower. The game drives locomotion from the **cinevva** clips
(`LOCOMOTION_POINTS` are `Walking`/`Running`/`Sprint`), so the cinevva
numbers govern. Note the cinevva `Sprint` (17 keys) is a **different**
clip from full16 `sprint` — its twin in full16 does not exist; the
cinevva `RunFast` is the full16 `sprint` retimed. And `Crouch Forward`
(49 keys) is a different clip from full16 `crouch_walk` (35 keys), not a
retime — different step lengths (0.497 vs 0.692 m).

## Verdicts vs the placeholder natives

The game uses the cinevva clips for the BlendSpace and full16 for
strafe, so verdicts use the cinevva number where a cinevva clip exists.
**Every placeholder is too fast. None is confirmed.**

| Constant (game_config.gd) | Placeholder | Measured clip | Measured | Verdict |
|---|---|---|---|---|
| `NATIVE_WALK` | 1.9 | `Walking` (cinevva) | **1.20 m/s** | **CHANGE to 1.20** — placeholder 58% too fast |
| `NATIVE_RUN` | 4.4 | `Running` (cinevva) | **2.34 m/s** | **CHANGE to 2.34** — placeholder 88% too fast |
| `NATIVE_SPRINT` | 7.0 | `Sprint` (cinevva) | **2.72 m/s** | **CHANGE to 2.72** — placeholder 157% too fast |
| `NATIVE_TAC_SPRINT` | 5.5 | `RunFast` (cinevva) | **3.86 m/s** | **CHANGE to 3.86** — placeholder 42% too fast |
| `NATIVE_STRAFE` | 1.4 | `strafe_left` 0.99 / `strafe_right` 1.06 (full16) | **1.03 m/s** (mean) | **CHANGE to 1.03** — placeholder 36% too fast |
| `NATIVE_CROUCH_WALK` | 1.77 | `Crouch Forward` (cinevva) | **0.50 m/s** | **CHANGE to 0.50** — placeholder 254% too fast |
| `NATIVE_ADS_WALK` *(bonus, not in the assigned six)* | 1.4 | `Walk Forward` (cinevva) | **0.79 m/s** | **CHANGE to 0.79** if ADS walk drives the `Walk Forward` clip |

Recommended `LOCOMOTION_POINTS` (from the cinevva clips):
`Idle 0.0, Walking 1.20, Running 2.34, Sprint 2.72`.

Assumptions the coordinator should confirm before applying:
- `NATIVE_TAC_SPRINT` has no BlendSpace point of its own; `RunFast` is
  assumed to be the tac-sprint visual because it is the fastest run clip
  in the cinevva file (3.86 m/s). If tac sprint is meant to play the
  `Sprint` clip, its native is 2.72, not 3.86.
- `NATIVE_CROUCH_WALK` is assumed to drive the cinevva `Crouch
  Forward` clip (0.50 m/s). If crouch locomotion uses the full16
  `crouch_walk` instead, the value is 1.19 m/s.

## System consequence the coordinator needs to see

The controller speeds (`WALK_SPEED` 4.8, `RUN_SPEED` 5.5,
`TAC_SPRINT_SPEED` 7.0) sit far above every measured clip speed — the
fastest clip in either file is full16 `sprint` at 4.83 m/s, and the
BlendSpace top point is cinevva `Sprint` at 2.72 m/s. With measured
natives, step-matching (`rate = clamp(speed / native, 0.5, 2.0)`) hits
the 2.0 clamp in the walk band above 2.4 m/s (feet cycle as if 2.40 m/s
while the body moves up to 4.8 m/s) and in the run band above 4.7 m/s.
Tac sprint is the exception: 7.0 / 3.86 = 1.81, inside the clamp. Also,
`drive()` picks the native by speed band, but the blend position is the
real speed — with truthful points the blend leaves the `Walking` clip
behind above ~1.8 m/s while the band logic still applies the walk native
up to 4.8 m/s, so band-native and blended-clip disagree through most of
the walk band. Fixing foot slide needs a coordinator decision (lower
controller speeds, raise `STEP_RATE_MAX`, pick the native from the
blended clip, or retime clips) — this report only supplies the numbers.
Note the placeholders did not solve this either: even at 1.9, walking at
4.8 m/s needs rate 2.5, already past the clamp.

## Flags — where the estimators disagree, and why

- **`crouch_walk` (full16) — CADENCE bob disagrees 50%.** Peaks and
  d-crossings agree exactly (1.71/s); the hips-bob count is 0.86/s
  because the second bob is very shallow (hips dip to 0.816 m vs a
  mid-range threshold of 0.800 m) and the mid-range rule misses it. The
  1.19 m/s speed stands on the two agreeing estimators. Note the steps
  are asymmetric in the source clip (0.81 m left, 0.57 m right; mean
  0.69 m).
- **`Casual_Walk` / `casual_walk` — swing range exceeds step by 40%.**
  Not a measurement error: cadences agree exactly (1.44 / 1.80). A
  casual gait has long ground contact — the planted foot drags backward
  well past the next strike — so the full swing range (0.585 m)
  overestimates the step (0.418 m). The step-based speed (0.60 /
  0.75 m/s) is the correct one.
- **Crouch clips — swing range exceeds step by 33–49%**
  (`Crouch Forward` 33%, `Crouch Backward` 36%, `Crouch Backward
  Left` 49%, `Crouch Backward Right` 36%). Same cause as above, worse
  in a crouch: the trailing foot stays planted longer. Cadences agree
  exactly (1.00/s everywhere), so the speeds stand. (`Crouch Forward
  Left`/`Right` are the exception at 0% — their swing is symmetric.)
- **`Walk Forward Right` — swing range exceeds step by 33%**
  (step 0.422 m vs `Walk Forward` 0.525 m / `Walk Forward Left`
  0.527 m). The diagonal-right clip is genuinely asymmetric in the
  source data; cadences agree (1.50/s). Speed 0.63 m/s as measured.
- **`Slide Exit` / `Slide Start` / `Climb Ledge` / `Jump Land` /
  `slide` (full16) / `lean_right` — CADENCE and/or RANGE flags on
  one-shot transitions, not steady gaits.** `Slide Exit` bob 2.00 vs
  peaks/cross 4.00/s and range +133%; `Slide Start` bob 3.60 vs 2.40/s;
  `Jump Land` cross 4.80 vs peaks 2.40 vs bob 0.80/s; `Climb Ledge`
  cross 6.40 vs peaks 3.20 vs bob 1.60/s; full16 `slide` range +289%
  (the feet slide, they don't step — the "step" concept does not apply).
  These numbers are not usable as locomotion speeds and are excluded
  from the verdicts.
- **Hips method vs stride method.** The Hips-displacement speed is
  ~0.000–0.011 m/s on every steady locomotion clip while the stride
  method gives 0.2–4.8 m/s. This is not a 15% disagreement to flag —
  it is the in-place finding itself: the clips carry no root motion, so
  the Hips method measures nothing and the stride method is the only
  applicable one.

## NOT locomotion (measured, excluded from the verdicts)

These clips have no step cycle; their "speed" numbers are sway, shuffle
or fall artifacts, not ground travel:

- `Idle` / `idle` (0.15 / 0.18 m/s) — breathing/sway foot shuffle.
- `Crouch Idle` / `crouch_idle`, `Climb Idle` (~0.00) — planted.
- `Pistol Aim Down` / `Neutral` / `Up`, `Pistol Idle`, `Pistol Reload`
  (0.00) — feet planted.
- `Bandage`, `Chest Open`, `Consume` (~0.00–0.01) — upper-body actions.
- `Jump` / `Jump Start` / `Jump Land` / `jump` / `land` — vertical
  actions; horizontal speed is not meaningful.
- `Dead` / `death` — body collapse (Hips travel 0.21–0.26 m/s is the
  fall); the feet flail, they don't step.
- `Climb Enter` / `Climb Exit` / `Climb Up` / `Climb Down` / `mantle` —
  vertical traversal, not ground travel.
- `Crouch Enter` / `Crouch Exit` — the body lowering/rising in place.
- `Slide` / `slide` — the feet slide rather than step.
- `lean_left` / `lean_right` — weight-shift leans; `lean_right`'s
  0.67 m/s is foot shuffle during the lean.
- `Sprint Enter` (1.37 m/s) — acceleration transition, not a steady gait.

## UAL natives (BUILD 11, Stream B, 2026-12-06)

Same foot-travel method, retargeted to UAL bone names
(`pelvis`/`foot_l`/`foot_r`) in `tools/measure_ual_clip_speeds.py`.
All four locomotion cadences agree (peaks = bob = cross), so the
numbers are trusted. Full table:
`out/b11-stream-b/ual-clip-speeds.md`, JSON
`out/b11-stream-b/ual-clip-speeds.json`.

| clip | dur (s) | step (m) | cadence (/s) | implied speed (m/s) |
|---|---|---|---|---|
| Walk_Loop | 1.333 | 0.611 | 1.50 | **0.917** |
| Walk_Formal_Loop | 1.333 | 0.611 | 1.50 | 0.916 |
| Jog_Fwd_Loop | 0.933 | 1.161 | 2.14 | **2.488** |
| Sprint_Loop | 0.667 | 1.004 | 3.00 | **3.013** |
| Crouch_Fwd_Loop | 2.000 | 0.579 | 1.00 | **0.579** |
| Walk_Carry_Loop | 2.000 | 0.611 | 1.00 | 0.611 |
| Zombie_Walk_Fwd_Loop | 1.333 | 0.183 | 2.25 | 0.411 |

Applied in code: `BlendEngine.LOCOMOTION_POINTS_2D` ladder
Idle 0 → Walk 0.92 → Jog_Fwd 2.49 → Sprint 3.01,
`FIRST_MOVING_NATIVE` 0.92, `MAX_NATIVE` 3.01,
`CROUCH_WALK_NATIVE` 0.58 (in `character_animation.gd`).

Retargeted strafe natives (BUILD 11, Stream B, 2026-12-06,
`tools/retarget_strafe_ual.gd`, `out/b11_ual_strafe_native.gd`):
`extra/strafe_left` and `extra/strafe_right` both **1.39 m/s**
(step 0.74 m lateral, cadence 1.87/s, clip 1.07 s) on the UAL rig.
The Mixamo source measured 1.19–1.20 m/s with the same method
(step 0.63–0.64 m) — the UAL leg geometry makes the step longer,
so the retargeted clips carry the higher native. Applied in code:
`BlendEngine.LOCOMOTION_POINTS_2D` strafe points (±1.39, 0);
the temporary Walk triangulation anchors are removed.

Headline: the UAL Sprint native (**3.01 m/s**) is well below the
Cinevva sprint native (4.83 m/s) and far below tac sprint (7.0 m/s),
so tac sprint plays the clip at **2.32x**. At 2.32x the cycle is
0.667 / 2.32 ≈ 0.29 s — 0.3 s-apart frames are again nearly
phase-aliased (the same sampling effect as the Cinevva G2 finding),
while per-0.3 s-window thigh ranges stay 60–69 deg, so the drive
advances phase and the "frozen" read is presentation, not drive.
Stage 3 must check the 2.32x sprint read at PvP distance.

Non-locomotion UAL notes: `Crouch_Fwd_Loop` carries a
RANGE-OVER-STEP 34% flag (swing range 0.778 vs step 0.579 — the
planted foot travels back past the next strike, the expected toe-off
overshoot, larger in a crouch); `Slide_Loop`/`Slide_Start`/`Slide_Exit`
and `ClimbUp_1m`/`LayToIdle` are not locomotion (no step cycle) — their
"speed" numbers are slide/fall artifacts.

## Reproduce

```sh
cd ~/workspace/try-hards-godot/tools
python3 measure_clip_speeds.py --json clip-speeds.json --md clip-speeds-table.md
```

Deterministic, stdlib only (`struct`, `json`, `math`, `bisect`,
`argparse`, `pathlib`), ~5 s for all 60 clips. Re-running must
reproduce `clip-speeds.json` byte-for-byte apart from nothing (no
timestamps or randomness in the output).

## Files written (this task only — no game files touched)

- `tools/measure_clip_speeds.py` — the measurement script.
- `tools/clip-speeds.json` — per-clip results for all 60 clips.
- `tools/clip-speeds-table.md` — the script's full output table.
- `docs/clip-speeds.md` — this report.

`game_config.gd` and `character_animation.gd` were **not** edited, per
the task. The coordinator applies the verdicts above.
