# BUILD 11 Blend Diagnosis — `out/build11-blended-showcase.mp4`

**Stream I (Blend Diagnosis) — read-only. No game code touched, no re-render, MP4 untouched.**
**Video:** `out/build11-blended-showcase.mp4`, 92.3 s, 1280×720 H.264, 20 fps, 1,846 frames,
MD5 `8dbaf68db9547507a5c2c1cfeefc0ed7` (Stream G re-render, commit `3601b05`).
**Verdict under test:** Patrick (2026-12-07 ~00:24 WAT): *"If that's how the vids was rendered the blending was not good enough."*

## 0. Bottom line

Patrick is right that the video *reads* as bad blending — but the core BlendEngine blends are
**measured clean**. The visible damage comes from **five specific defects**, only two of which are
engine blending issues. Ranked:

| # | Time | What the viewer sees | Measured | Class |
|---|------|----------------------|----------|-------|
| 1 | **44.70 s** | The 1 m ledge **vanishes in one frame** (a third of the frame disappears) | masked MAD **29.57**, ×9.1 global / ×6.6 local; the **only** ffmpeg scene spike in the whole MP4 | REEL artifact (set change) |
| 2 | **45.70 s** | Prone entry: sprinting man **snaps toward the floor** in ~3 frames | peak **14.45**, ×4.5 global / **×72 vs the idle baseline** the eye was adapted to | ENGINE-adjacent (0.15 s xfade from a mid-sprint pose) + reel |
| 3 | **53.45–53.75 s** | Knockback: man goes **vertical → horizontal in 4 frames** (0.2 s), rifle flung overhead | peak **13.21**, ×4.1 global / **×100 vs local idle** | ENGINE (clip velocity + 0.08 s fade-in too short for a full-body fall) |
| 4 | **54.95 s / 57.15 s** | Death fall + respawn: the body **melts/squashes flat for 2–3 frames** mid-stand-up, then re-inflates | peaks **10.08 / 9.55**; body bbox height **363 → 40 px**, mask area dips to **434** mid-morph | ENGINE (linear xfade between lying-flat ↔ standing cannot interpolate cleanly) |
| 5 | **65.6–88.8 s (OMNI)** | Back third of the reel is **constantly turning**: 167° U-turn to open "SPRINT FORWARD", a 180° turn inside "SPRINT FORWARD", turns straddling slide starts, camera lagging up to 1.2 s | OMNI sprint steady median **6.71–8.29** vs **4.15** early sprint; peaks 9.5–9.9 | REEL artifact (yaw state leaks across segments) |
| 6 | 59.85 / 62.45 / 39.45 s | Melee hook, roll, mantle entries are fast but not pops | peaks 7.1–9.1, ×2.2–2.8 | ENGINE, minor (clip velocity) |
| 7 | 0.00–0.05 s | **First frame of the video is black** | pair-1 MAD **209.16** | REEL artifact (capture lag) |

**What is fine (measured, not assumed):** every locomotion speed step (idle→walk→jog→sprint,
run→walk, slide-exit→run, run→idle), all 3 slide chains, all 3 jump chains, crouch in/out,
aim/fire/reload — all peak ≤2.1× the global baseline. The damped blend vector (12/s) and the
0.08–0.25 s fades do their job. There is **no pose-mismatch pop at any clip boundary**:
every join-pair MAD except the box/prone is ≤2.1× baseline, and OneShot fires show
**0.07–0.17 MAD on the fire frame itself** — the motion peaks 2–4 frames later and tracks the
*clip's own velocity*, not a blend discontinuity.

## 1. Method

- **Source frames:** `out/b11_blended_frames/frame_%04d.png` (1,846 PNGs, 960×540, 20 fps) —
  the pre-stitch render frames, pixel-identical to the MP4 source before x264. All deltas below
  are computed on these, at **full frame rate** (1,835 consecutive pairs).
- **Metric:** mean absolute pixel difference (0–255 grayscale, half-res 480×270) per consecutive
  pair. `mad_full` = whole frame; `mad_masked` = frame excluding the top label band (y<64) and
  the bottom subtag (y>500), so label swaps cannot fake a blend pop. 3×3 zone MADs localise
  each spike (camera vs pose vs label). Side zones (ml/mr) sit at ~0.0–0.2 almost everywhere:
  the set is featureless (uniform floor, vertical sky gradient), so **every spike is the
  character or the box** — the metric is effectively a character-motion meter.
- **MP4 cross-check:** `ffmpeg select='gt(scene,0.10)'` on the MP4 finds exactly **one** real
  scene change: **t=44.7 s** (plus the first I-frame). No literal cuts anywhere else.
- **Baselines (steady mid-segment masked MAD):** global steady-loco median **3.24**; per-activity:
  idle **0.20**, walk **2.03**, jog **3.11**, sprint **4.15**, crouch-walk **1.03**, slide-exit run
  **4.05**. Verdicts use the global ratio, but for events that start from idle the **local**
  ratio is the honest perceptual number (the eye was adapted to a near-still 0.2 frame).
- **Verdict scale (× global baseline 3.24):** <2.0 smooth · 2.0–3.5 elevated · 3.5–6.0 POP ·
  >6.0 SNAP / reads-as-cut.
- **Schedule (exact, not nominal):** the SEGS table sums to 91.80 s = 1,836 frames, but the render
  has 1,846. Simulating `_seg_elapsed += 0.05` in float64 reproduces **exactly 1,846 frames**,
  so every logical segment boundary (first logical frame L) is known exactly.
  Two consequences: (a) nominal cumulative times drift up to +0.55 s by the end of the reel —
  all times below are the corrected viewer times; (b) the saved PNGs lag the logical state by
  one frame (PNG #f shows state S(f−1); PNG #1 is blank), so a change driven in logical frame L
  first appears in the pair (L → L+1). All join/event times below are stated in those terms
  and cross-checked against the ffmpeg 44.7 s spike.
- **Eyes:** 20+ stills read directly (listed in §5), plus a colour-segmented character bbox
  track (height/width/area per frame) around prone/death/respawn to separate pose from camera.
- **Raw data:** `out/b11-blend-diagnosis/frame_deltas.csv` (all 1,835 pairs + zones),
  `analysis2.json` (joins + events), `schedule_sim.json` (exact frame schedule),
  `events.json`; scripts `measure.py`, `analyze.py`, `analyze2.py`, `yaw_sim.py`.

## 2. Ranked worst offenders (detail)

### #1 — 44.70 s, join → `7 LAND -> RUN`: the ledge vanishes (SNAP, reel artifact)
- Join-pair masked MAD **29.57** (×9.1 global, ×6.6 vs the local sprint ~4.5). Zones: mid-left
  **56.9**, bottom-centre **65.0** — the box's footprint. Next pairs stay elevated (7.69, 5.49…)
  while the camera finishes a 135° orbit (see §4a).
- Viewed: frame 893 shows the grey ledge filling the whole left third of the frame; frame 895
  it is simply gone. The character's pose change at the same join is small (jump-land → run).
- Cause: `_seg_start` — `if label begins with "7  LAND": _box.visible = false`. A deliberate
  driver choice (the box would occlude later slides) executed as a one-frame pop-out.
- Fix (reel): keep the box for the whole reel, or fade/slide it out over ~0.5 s, or end the
  mantle section with a real cut. This one defect is almost certainly the single biggest thing
  Patrick saw — it is the only event in the video that registers as a scene change to ffmpeg.

### #2 — 45.70 s, join → `8 IDLE -> PRONE`: snap to the floor (POP, engine-adjacent + reel)
- Join pair 7.99, peak **14.45** at +0.10 s (pairs 915–916), sustained 9–14 for 5 frames, then
  8–9 for the whole fall. ×72 vs the local idle baseline (0.20).
- Viewed: frame 915 is still a **mid-sprint pose** (leg extended back, torso pitched ~30°,
  rifle vertical at the side); frame 917 is upright standing; by frame 932 the bbox height has
  shrunk 315 → 129 px (body on the floor) over ~0.75 s.
- Cause (three stacked): (i) the segment jumps straight from sprint (blend 6.0) to a state
  travel — the 0.15 s Alive→Prone xfade starts from **whatever mid-stride pose the sprint
  cycle was in** and has 3 frames to morph it to the reversed clip's standing start pose;
  (ii) the reversed `LayToIdle` then plays the fall at 1× in ~0.75 s, which is fast for a
  lie-down; (iii) the lying camera move (`_cam_dist` 1.0→1.5, `_look_y` 1.0→0.4, both at
  0.8/s) starts the same frame, so the frame reframes while the body falls.
- Fix: bleed the blend to 0 and let the character settle for ~0.3 s *before* travelling;
  lengthen Alive→Prone xfade to 0.35–0.50 s; slow the reversed clip (TimeScale ~0.7) or use a
  dedicated lie-down clip; ease the camera (ramp the dolly/look velocity instead of a
  `move_toward` velocity step).

### #3 — 53.45–53.75 s, `9 HEAVY HIT - KNOCKBACK`: vertical → horizontal in 4 frames (POP, engine)
- Join-pair MAD **0.13** (nothing on the fire frame), then 8.53 / 10.96 / 10.88 / **13.21** /
  9.64 over pairs 1071–1075 — ×100 vs local idle.
- Viewed: frame 1070 standing idle; frame 1074 **fully horizontal, head down-left, feet
  up-right, rifle flung overhead**. The body covers the whole fall in ~0.25 s.
- Cause: the `Hit_Knockback` clip's own velocity. The 0.08 s fade-in only softens the first
  1–2 frames; the clip then whips the body flat faster than the eye can track as continuous
  motion. (Side note, not this stream's fix: the clip is raw UAL2 — no grip overwrite — so
  the rifle follows the flailing hand overhead. Stream H owns the grip.)
- Fix (engine): raise the fade-in for knockback-class full-body displacement clips to
  0.15–0.20 s (a new `FADE_IN_HEAVY` entry, not a change to the 0.08 s action band), and/or
  slow the clip, and/or split it into stagger-then-fall. This is the one place where the
  "0.08 s is too short" suspicion is actually right — but only for this clip class.

### #4 — 54.95 s death / 57.15 s respawn (and 48.25 s prone→stand): the melt (POP, engine)
- Death: join pair 0.17, then 10.08 / 9.72 / 9.48 sustained ~6 frames (fall + camera pullback
  starting together). Respawn: join pair 0.00, then 7.26 → **9.55**, sustained ~15 frames.
  Prone→stand shows the **identical** 15-frame MAD sequence (5.08, 6.82, 8.02, 8.79, 9.32,
  6.57, 7.09, 7.58, 7.87, 8.37, 8.92, 9.41, 8.09, 6.32, 6.31) — same deterministic transition.
- Viewed + bbox: the fall/rise themselves are gradual (death bbox height 363 → 132 over
  ~19 frames; respawn rise over ~15 frames). The ugly part is the **xfade midpoint**: at
  prone-out frame 967 the body bbox collapses to **h=40 px, w=198** (lying-flat ↔ standing
  interpolating through each other), and mask area dips to **434** at frame 970 (normal
  ~1,000–1,900) — the character visibly squashes/flattens for 2–3 frames, then re-inflates.
  Respawn frame 1148 shows the same dip (area 542). The camera dolly (1.5↔1.0 over 0.625 s)
  runs through the whole thing, so the frame is also reframing.
- Cause: a linear 0.15–0.25 s xfade between poses ~1 m apart in pelvis height with limbs in
  totally different configurations has no clean intermediate — the midpoint is a collapsed
  body. **Lengthening the fade makes the melt longer, not better.**
- Fix (engine): do not crossfade lying↔standing. Play the transition as a clip — the reel
  already owns the right asset (`LayToIdle` for stand-up, its reverse for lie-down) — and
  ease the camera dolly/look instead of stepping its velocity from 0 to 0.8/s in one frame.
  For death, the fall itself is fine once the camera stops jumping at the same instant.

### #5 — OMNI section 65.6–88.8 s: the reel never stops turning (elevated, reel artifact)
- Simulated the driver's `_yaw` / `_cam_yaw` state machine at 20 fps (script `yaw_sim.py`).
  `_yaw_target` is set by `walk_box` (seg 19, to face the ledge) and **never reset to
  BASE_YAW afterwards** — plain `loco` segments without a `yaw` param leave it alone.
  - Seg 19: character turns **167°** in 0.65 s to face the box; yaw stays at 334.1° through
    segs 20–35 (camera compensates, so framing is preserved — verified in stills).
  - Seg 22: camera override releases; `_cam_yaw` orbits **135°** (31.7° → 166.7°) in ~0.94 s
    while the character sprints — the same second the box vanishes (#1).
  - Seg 36 `OMNI SPRINT FORWARD`: `_yaw_target` is finally BASE_YAW again, so the segment
    **opens with a 167° U-turn** (0.65 s) and the camera chases for **1.16 s** of a 2.0 s
    segment. Steady median 6.71 vs 4.15 for early sprint.
  - Seg 40–41 `CUT RIGHT`: the 180° turn needs 0.95 s but the turn segment is only 0.6 s —
    the turn **straddles the slide start**; the slide begins while still turning.
  - Seg 43–46: `CUT BACK` + `360 FLOW - SPRINT FORWARD` is a **180° turn** (0.7 s) with the
    camera doing a full 360° orbit across the section; seg 46 steady median **8.29**.
  - Seg 49 `BACK TO SPRINT` has no yaw param, so the character is **still facing left**
    through it; seg 50 corrects with another 90° turn.
- Fix (reel): reset `_yaw`/`_yaw_target`/`_cam_yaw` at segment starts (or give every turn
  segment a settle allowance: yaw needs 0.7 s for 180° at 4.5 rad/s, camera needs 1.2 s at
  2.5 rad/s — the 0.6 s turn segments are shorter than both). In the game this pattern does
  not occur the same way (the player steers continuously); the 4.5 / 2.5 rad/s rates are the
  tuning knobs if it ever does.

### #6 — Melee / roll / mantle / jump-land entries (elevated, engine, minor)
- Melee hook 59.85 s: peak 9.11 (+0.10 s). Roll 62.45 s: peak 8.23, sustained ~7–8 through
  the roll. Mantle 39.45 s: peak 7.92 (+0.15 s). Jump-land (dismount) 43.10 s: peak 7.12.
  All ×2.2–2.8 global — fast clip motion (a hook swing, a whole-body roll), entries clean
  (join-pair MADs 2.2–4.5). Viewed: the hook and the roll read as fast actions, not cuts;
  the roll's rifle sticks out sideways from the extended hand for a frame or two.
- Fix (optional): `FADE_IN_TRANSIENT` 0.08 → 0.12 s for melee/roll only. No change needed
  for jump-land.

### #7 — 0.00–0.05 s: the video opens on a black frame (reel artifact)
- Pair 1 MAD **209.16**; PNG #1 is pure black, PNG #2 is the first real image. Cause: the
  driver saves `get_viewport().get_texture().get_image()` in `_process` before the first
  render has happened. 0.05 s of black is minor on its own — but it is the first thing
  Patrick sees, and his first-second rule (MEMORY.md, 2026-12-07) makes the opening frame
  count double.
- Fix (reel): drop frame 1 in the stitch, or render one warm-up frame before saving.

## 3. The four suspects — findings

### (a) Segment joins: does the driver reset anything that reads as a cut?
Mostly no — and the numbers prove it. `_seg_start` resets only `_fired` (the fire-once guard)
and `_move_active`; it does **not** reset `_blend_vec`, `_crouch_blend`, `_yaw`, the tree, or
any OneShot. 49 of 52 joins peak ≤2.9× baseline. The three exceptions are all named causes,
not a generic join reset: the box hide (#1), the sprint→prone state travel (#2), and the
mantle camera-override release (seg 22, feeds #1). The label swap at every join contributes
only a small top-band bump (band MAD p99 6.5, median 0.02). **Verdict: the join mechanism is
clean; the reel's defects are three specific `_seg_start` behaviours, not the joins.**

### (b) Short fade-ins (0.08 s = 1.6 frames): do they read as cuts?
**No — measured, at every OneShot fire.** Join-pair MADs at the fire frame: fire 1.30,
reload 0.07, aim-out 0.23, hit-chest 0.12, hit-head 0.15, knockback 0.13, death 0.17,
respawn 0.00, melee 4.41 (mid-run, not a fire artifact), roll 4.49 (mid-run). The OneShot
request takes ~1 frame to register and the fade ramps over the next 1–2; the visible motion
peaks 2–4 frames after the fire and tracks the clip. The 0.08 s fade-in is doing its job.
The single exception is knockback (#3), where the *clip* is too fast for any 0.08 s fade.
**Verdict: do not lengthen the 0.08 s band globally — it would dull the responsive actions
that currently read perfectly (fire/reload/aim are the cleanest in the reel).**

### (c) Abrupt speed steps: does the damped blend vector still pop?
**No.** Idle→walk→jog→sprint join peaks: 3.66 / 3.97 / 4.40 (≤1.6×). Run→walk 5.36 (1.7×).
Slide-exit→run 5.14 (1.6×). Run→idle 6.91 (2.1×, elevated by the sprint cycle phase, not a
jump). Damping 12.0/s at 20 fps moves the blend 0.6/frame: a 2 m/s step arrives in 4 frames
(0.2 s), a full 0→6 m/s step in 10 frames (0.5 s). No 1-frame pose jump anywhere in the
locomotion data. **One real divergence found while checking this:** the reel builds a
`TimeScale` node but **never sets** `parameters/Alive/TimeScale/scale` (no such set call
exists in `b11_blended_reel.gd`; the game sets it in `character_animation.gd:1739` via
`P_TIMESCALE`). So reel locomotion clips play at native cadence while the blend position
says 2/4/6 m/s — cadence does not step with speed. Viewed stills (frame 105, mid walk→jog)
show no leg-doubling or scissoring, so this did not produce a visible pop in this render,
but it is a reel-vs-game divergence to fix on the next render (drive it exactly like the game).
The crouch branch has the same gap (no `CrouchTimeScale` in the reel).

### (d) Clip-boundary pose mismatch: is there a jump the blend has to cover?
**None measured at any blend boundary.** Join-pair MAD is the direct measure of "end pose of
A vs start pose of B, first blended frame" — all joins except box/prone sit at or below the
local steady level of the *destination* motion. Specifically: Walk→Jog 3.97, Sprint→Slide
3.58, SlideExit→Run 4.47, JumpLand→Run 3.42 / 4.94, LayToIdle entry/exit n/a (state travel,
see #4). The apparent mismatches are elsewhere: prone_in starts its xfade from a live
mid-sprint pose rather than from a settled pose (#2), and the lying↔standing xfades have no
clean intermediate at all (#4). **Verdict: no clip-pair mismatch; the two problem transitions
are state-travel geometry, not clip boundaries.**

## 4. Reel artifacts vs engine issues

| Finding | Class | Affects the APK? |
|---------|-------|------------------|
| #1 box vanish @44.70 | Reel (`_seg_start` hide) | No |
| #2 prone entry snap | Engine-adjacent: 0.15 s xfade + reversed-clip speed + camera velocity step; reel: sprint→prone with no settle | **Yes** — same travel + xfade + camera code paths exist in the game (`character_animation.gd` Prone/Dead states, `_cam_dist`/`_look_y` equivalents) |
| #3 knockback whip | Engine: clip velocity + fade-in table | **Yes** — same OneShot + fade table drives the game |
| #4 lying↔standing melt | Engine: linear xfade between far-apart poses | **Yes** — same StateMachine xfade in the game |
| #5 OMNI yaw/camera orbits | Reel (yaw leak, 0.6 s turn segments) | No as staged; rates (4.5 / 2.5 rad/s) are game tuning knobs |
| #6 melee/roll/mantle speed | Engine, minor | Yes, minor |
| #7 black first frame | Reel (capture lag) | No |
| TimeScale never driven in reel | Reel divergence (game drives it) | No — but the next reel must match the game or it is not testing the real blend |
| Mantle fade 0.08/0.25 in reel vs 0.10/0.20 in game | Reel divergence (generic `full` loop) | No |

## 5. Per-transition diagnosis (full tables)

Times are viewer times (pair time = first logical frame / 20). `peak` = max masked MAD in the
join pair + next 2 pairs (joins) or in the 4 frames from the fire frame (events). Ratio is vs
the global steady baseline 3.24. `*` = local-baseline multiple where the origin is idle
(idle baseline 0.20) — the perceptually honest number.

### 5a. Segment joins (52)

| # | Join → | t (s) | join-pair | peak | ×base | Verdict | Likely cause |
|---|--------|-------|-----------|------|-------|---------|--------------|
| 1 | 1 IDLE | 1.55 | 0.22 | 0.22 | 0.1 | smooth | — |
| 2 | 1 IDLE -> WALK | 3.05 | 3.66 | 3.66 | 1.1 | smooth | damped step, 4-frame arrival |
| 3 | 1 WALK -> JOG | 5.05 | 3.97 | 3.97 | 1.2 | smooth | damped step |
| 4 | 1 JOG -> SPRINT | 7.05 | 2.54 | 4.40 | 1.4 | smooth | damped step |
| 5 | 3 SPRINT -> SLIDE | 9.05 | 3.58 | 5.03 | 1.6 | smooth | SlideStart 0.08 s fade-in |
| 6 | 3 SLIDE EXIT -> RUN | 12.10 | 4.47 | 5.14 | 1.6 | smooth | exit chain clean |
| 7 | 4 RUN -> WALK | 13.60 | 5.36 | 5.36 | 1.7 | smooth | damped step down |
| 8 | 4 WALK -> CROUCH | 15.10 | 5.90 | 5.90 | 1.8 | smooth | crouch lerp 10/s |
| 9 | 4 CROUCH WALK | 16.60 | 2.09 | 2.09 | 0.6 | smooth | — |
| 10 | 4 CROUCH -> STAND | 18.60 | 4.47 | 5.39 | 1.7 | smooth | crouch lerp |
| 11 | 5 RUN -> JUMP | 20.10 | 2.97 | 5.76 | 1.8 | smooth | JumpStart 0.08 s fade-in |
| 12 | 5 LAND -> RUN | 23.75 | 3.42 | 4.96 | 1.5 | smooth | land chain clean |
| 13 | 5 NINJA JUMP | 24.75 | 4.00 | 6.94 | 2.1 | elevated | ninja start clip velocity |
| 14 | 5 LAND -> RUN | 28.10 | 4.94 | 4.94 | 1.5 | smooth | land chain clean |
| 15 | 6 IDLE -> PISTOL AIM | 29.10 | 5.42 | 6.06 | 1.9 | smooth | AimShot 0.08 s fade-in |
| 16 | 6 FIRE | 31.10 | 1.30 | 1.30 | 0.4 | smooth | upper-body OneShot, cleanest in reel |
| 17 | 6 RELOAD | 32.70 | 0.07 | 1.60 | 0.5 | smooth | 0.10 s fade-in |
| 18 | 6 AIM -> IDLE | 34.90 | 0.23 | 3.59 | 1.1 | smooth | AimShot fade-out 0.15 s |
| 19 | 7 WALK -> MANTLE | 36.40 | 4.83 | 4.83 | 1.5 | smooth | walk-to-box + 167° turn (0.65 s) |
| 20 | 7 CLIMB UP 1m | 39.45 | 2.23 | 6.06 | 1.9 | smooth | MantleShot entry (+0.15 s) |
| 21 | 7 ON TOP - JUMP DOWN | 41.05 | 3.37 | 4.71 | 1.5 | smooth | jump chain |
| 22 | 7 LAND -> RUN | 44.70 | **29.57** | **29.57** | **9.1** | **SNAP** | **ledge box hidden in one frame** |
| 23 | 8 IDLE -> PRONE | 45.70 | 7.99 | **14.45** | **4.5** (×72 local) | **POP** | 0.15 s xfade from mid-sprint + fast fall + camera step |
| 24 | 8 PRONE -> STAND | 48.25 | 0.00 | 6.82 | 2.1 | elevated | lying→standing melt + camera dolly-in (sequence peaks 9.41 @48.85) |
| 25 | 9 HIT - CHEST | 50.25 | 0.12 | 3.22 | 1.0 | smooth | OneShot entry clean |
| 26 | 9 IDLE | 51.45 | 0.14 | 0.17 | 0.1 | smooth | — |
| 27 | 9 HIT - HEAD | 52.25 | 0.15 | 1.68 | 0.5 | smooth | OneShot entry clean |
| 28 | 9 HEAVY HIT - KNOCKBACK | 53.45 | 0.13 | 8.53 | 2.6 | elevated | clip whips body flat — event peak 13.21 @53.70, see §5b |
| 29 | 9 HIT -> DEATH | 54.95 | 0.17 | 10.08 | 3.1 (×59 local) | **POP** | Death01 fall + camera pullback velocity step |
| 30 | 9 RESPAWN -> IDLE | 57.15 | 0.00 | 8.39 | 2.6 | elevated | lying→standing melt + camera dolly-in (sequence peaks 9.55 @57.40) |
| 31 | 10 RUN | 58.65 | 1.92 | 3.57 | 1.1 | smooth | — |
| 32 | 10 RUN -> MELEE HOOK | 59.85 | 4.41 | 9.11 | 2.8 | elevated | hook swing velocity |
| 33 | 10 RUN | 61.45 | 5.92 | 7.87 | 2.4 | elevated | melee exit → run |
| 34 | 10 RUN -> ROLL (DODGE) | 62.45 | 4.49 | 7.63 | 2.4 | elevated | roll clip velocity |
| 35 | 10 RUN -> IDLE | 64.45 | 6.91 | 6.91 | 2.1 | elevated | damped step down, sprint phase |
| 36 | OMNI SPRINT FORWARD | 65.65 | 4.26 | 6.33 | 2.0 | smooth | opens with 167° U-turn (see §2 #5) |
| 37 | OMNI CUT LEFT | 67.65 | 5.42 | 5.42 | 1.7 | smooth | 90° turn, 0.6 s segment |
| 38 | OMNI SLIDE LEFT | 68.25 | 6.76 | 9.41 | 2.9 | elevated | slide start + turn completion |
| 39 | OMNI SLIDE EXIT -> SPRINT | 71.30 | 4.80 | 7.58 | 2.3 | elevated | exit chain + camera settle |
| 40 | OMNI CUT RIGHT | 72.30 | 7.73 | 7.73 | 2.4 | elevated | 180° turn starts (straddles slide) |
| 41 | OMNI SLIDE RIGHT | 72.90 | 7.15 | 8.51 | 2.6 | elevated | slide while still turning |
| 42 | OMNI SLIDE EXIT -> SPRINT | 75.95 | 3.96 | 5.48 | 1.7 | smooth | — |
| 43 | OMNI CUT BACK | 76.95 | 6.33 | 8.35 | 2.6 | elevated | 90° turn + camera chase |
| 44 | OMNI SLIDE BACKWARDS | 77.55 | 4.67 | 7.92 | 2.4 | elevated | backwards slide |
| 45 | OMNI SLIDE EXIT -> SPRINT | 80.60 | 4.64 | 5.87 | 1.8 | smooth | — |
| 46 | OMNI 360 FLOW - SPRINT FORWARD | 81.60 | 5.02 | 7.18 | 2.2 | elevated | opens with 180° turn |
| 47 | OMNI 360 FLOW - CUT LEFT | 83.10 | 5.62 | 5.62 | 1.7 | smooth | 90° turn |
| 48 | OMNI 360 FLOW - SLIDE LEFT | 83.70 | 6.68 | 9.07 | 2.8 | elevated | slide start |
| 49 | OMNI 360 FLOW - BACK TO SPRINT | 86.75 | 4.88 | 7.32 | 2.3 | elevated | still facing left (no yaw param) |
| 50 | OMNI 360 FLOW - CUT FORWARD | 88.25 | 8.02 | 9.50 | 2.9 | elevated | 90° turn + camera chase |
| 51 | OMNI 360 FLOW - SPRINT FORWARD | 88.85 | 4.91 | 5.72 | 1.8 | smooth | — |
| 52 | END TRY HARDS BUILD 11 | 90.35 | 5.08 | 5.08 | 1.6 | smooth | damped step to idle |

### 5b. In-segment transitions (73 events; duplicates are the same fire measured once)

| Seg | Event | t (s) | peak | ×base | Verdict |
|-----|-------|-------|------|-------|---------|
| 0 | title, speed 0 | 0.05 | 209.16 | 64.6 | black frame 1 (capture artifact, not a blend) |
| 2–4 | idle→walk / walk→jog / jog→sprint steps | 3.05 / 5.05 / 7.05 | 3.66 / 3.97 / 4.88 | 1.1 / 1.2 / 1.5 | smooth |
| 5 | SlideStart / SlideLoop / SlideExit+fadeout | 9.05 / 9.75 / 10.75 | 5.74 / 5.52 / 4.08 | 1.8 / 1.7 / 1.3 | smooth |
| 8–10 | walk→crouch / crouch walk / crouch→stand | 15.10 / 16.60 / 18.60 | 5.90 / 2.09 / 5.39 | 1.8 / 0.6 / 1.7 | smooth |
| 11 | JumpStart / JumpLoop / JumpLand+fadeout | 20.10 / 21.25 / 22.15 | 5.76 / 3.97 / 6.29 | 1.8 / 1.2 / 1.9 | smooth |
| 13 | NinjaStart / JumpLoop / NinjaLand+fadeout | 24.75 / 25.55 / 26.45 | 6.94 / 4.00 / 6.10 | 2.1 / 1.2 / 1.9 | smooth–elevated |
| 15–18 | Aim fire / Fire #1 / Fire #2 / Reload / Aim fade-out | 29.10 / 31.10 / 31.80 / 32.70 / 34.90 | 6.06 / 1.30 / 1.44 / 1.88 / 3.81 | 1.9 / 0.4 / 0.4 / 0.6 / 1.2 | smooth |
| 19 | walk-to-box + camera to side view | 36.40 | 4.83 | 1.5 | smooth |
| 20 | MantleShot fire | 39.45 | 7.92 | 2.4 | elevated (clip entry) |
| 21 | JumpStart / JumpLoop / JumpLand+fadeout (dismount) | 41.05 / 42.20 / 43.10 | 4.71 / 3.77 / 7.12 | 1.5 / 1.2 / 2.2 | smooth–elevated |
| 22 | box hidden (same frame as join) | 44.70 | 29.57 | 9.1 | **SNAP** |
| 23 | travel Prone | 45.70 | 14.45 | 4.5 | **POP** |
| 24 | travel Alive (prone→stand) | 48.25 | 8.02 | 2.5 | elevated (melt + dolly) |
| 25–27 | Hit_Chest / Hit_Head fires | 50.25 / 52.25 | 3.22 / 1.68 | 1.0 / 0.5 | smooth |
| 28 | Hit_Knockback fire | 53.45 | 10.96 | 3.4 | **POP** (peaks 13.21 @53.70) |
| 29 | travel Dead | 54.95 | 10.08 | 3.1 | **POP** (fall + camera step) |
| 30 | travel Alive (respawn) | 57.15 | 9.11 | 2.8 | elevated (melt + dolly) |
| 32 | MeleeShot fire | 59.85 | 9.11 | 2.8 | elevated (hook velocity) |
| 34 | RollShot fire | 62.45 | 7.70 | 2.4 | elevated (roll velocity) |
| 38 | SlideStart / Loop / Exit (left) | 68.25 / 68.95 / 69.95 | 9.41 / 7.56 / 6.86 | 2.9 / 2.3 / 2.1 | elevated (turn overlap) |
| 41 | SlideStart / Loop / Exit (right) | 72.90 / 73.60 / 74.60 | 8.51 / 6.75 / 5.14 | 2.6 / 2.1 / 1.6 | elevated–smooth |
| 44 | SlideStart / Loop / Exit (backwards) | 77.55 / 78.25 / 79.25 | 7.93 / 8.31 / 7.03 | 2.4 / 2.6 / 2.2 | elevated |
| 48 | SlideStart / Loop / Exit (360 flow) | 83.70 / 84.40 / 85.40 | 9.29 / 7.51 / 6.78 | 2.9 / 2.3 / 2.1 | elevated (turn overlap) |
| 37/40/43/47/50 | turn steps (yaw targets) | 67.65 / 72.30 / 76.95 / 83.10 / 88.25 | 5.50 / 7.73 / 8.38 / 5.62 / 9.50 | 1.7–2.9 | smooth–elevated (camera lag, not pose pops) |

Full per-event rows (73, incl. per-segment blend steps) are in
`out/b11-blend-diagnosis/analysis2.json`.

## 6. Recommended fix direction (per issue — for the fix stream, not this one)

1. **Box (#1, reel, do first — biggest single win):** never hide set dressing mid-reel.
   Keep the ledge for all 53 segments, or fade it out over ≥0.5 s, or end the reel at the
   mantle section with a real cut. Expected effect: removes the only scene-change spike.
2. **Prone entry (#2, engine + reel):** settle to idle before travelling to Prone (bleed the
   blend to 0, ~0.3 s); lengthen Alive→Prone xfade 0.15 → 0.35–0.50 s; slow the reversed
   `LayToIdle` (TimeScale ~0.7); ease the lying camera move (ramp `_cam_dist`/`_look_y`
   velocity over ~0.3 s instead of a one-frame velocity step).
3. **Knockback (#3, engine):** new `FADE_IN_HEAVY` 0.15–0.20 s for full-body displacement
   OneShots (knockback-class only — do not touch the 0.08 s action band); consider slowing
   the clip or splitting stagger-then-fall.
4. **Lying↔standing (#4, engine):** stop crossfading between lying-flat and standing.
   Play the transition as a clip (`LayToIdle` for stand-up, its reverse for lie-down) and
   ease the camera dolly. Longer linear xfades will only show the melt for longer.
5. **OMNI yaw (#5, reel):** reset `_yaw`/`_yaw_target`/`_cam_yaw` at segment starts; give
   turn segments a settle allowance (yaw 180° needs 0.7 s at 4.5 rad/s; camera needs 1.2 s
   at 2.5 rad/s — the 0.6 s turn segments are shorter than both). Never start a slide while
   the turn is unfinished.
6. **Melee/roll (#6, engine, optional):** `FADE_IN_TRANSIENT` 0.08 → 0.12 s for melee/roll
   only.
7. **Opening (#7, reel):** drop PNG frame 1 (black) from the stitch or render a warm-up frame.
8. **Reel fidelity (before the next render):** drive `parameters/Alive/TimeScale/scale` exactly
   like the game (`character_animation.gd:1739`), and use `FADE_IN_MANTLE`/`FADE_OUT_MANTLE`
   (0.10/0.20 s) for the mantle shot instead of the generic transient values — otherwise the
   reel is not testing the real blend.
9. **Do not do:** do not lengthen the 0.08 s fade-ins globally; do not raise/lower
   `LOCOMOTION_DAMP_RATE` (12.0/s is measured working — every speed step is clean); do not
   lengthen the lying↔standing xfades as a fix for the melt.

## 7. What was confirmed by eye (stills read)

- 0001 black / 0002 first real frame (opening black frame).
- 0893 → 0895: ledge fills left third, then gone; rifle flips horizontal→vertical with the
  land pose (grip, Stream H's area — noted, not diagnosed here).
- 0914 → 0917 → 0920: sprint pose → upright → body shrinking to the floor over ~0.75 s
  (bbox h 315 → 129); the 14.45 spike is the xfade out of the mid-sprint pose + fall start.
- 1070 → 1074: standing → fully horizontal in 4 frames, rifle overhead.
- 1099 / 1100 / 1101: death join frames look near-identical standing — the 10.08 spike is
  the fall + camera velocity step beginning, not a pose jump.
- 1146: respawn mid-rise, body still bent double, camera high looking down (dolly lagging).
- 0105: mid walk→jog blend — gait coherent, no leg-doubling (TimeScale gap not visibly
  harmful in a still).
- 1199 melee hook / 1252 roll: fast but readable actions; roll rifle sticks out sideways.
- 0160 vs 1640: early sprint vs 360-flow sprint — same framing and scale once turns settle
  (bbox extents at 1343–1345 are pixel-identical to 155–157: the sprint loop itself is stable).

## 8. Caveats / what could not be measured

- MAD measures pixel change, not pose error: a fast clip and a blend pop can score alike.
  They were separated here by (a) the join-pair value (discontinuity test), (b) the bbox
  track (pose trajectory), and (c) direct still inspection. Where the three disagreed, the
  stills decided — see §7.
- The yellow-segmentation bbox is shading-sensitive (sunlit parts only); extents and
  trajectories are reliable, absolute areas are not — area is used only as a relative dip
  indicator (434 vs ~1,000–1,900) at the xfade midpoints.
- Pose mismatch was measured at the pixel level (join-pair MAD), not at the skeleton level
  (no joint-angle comparison was run — the render frames carry no skeleton data). The pixel
  test is the one that matters for what Patrick saw.
- The grip (rifle orientation in hand) is Stream H's work and is excluded from verdicts here
  except where it contributes to a spike (knockback rifle-overhead, roll rifle-sideways).
