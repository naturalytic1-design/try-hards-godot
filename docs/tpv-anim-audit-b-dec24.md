# TPV anim audit B — crouch/prone/mantle/dive/idle/omni (2026-12-24)

Base: origin/main `26cc020`. Branch `tpv-anim-dec24-b`.
Tool: `tools/tpv_anim_audit_b_dec24.tscn` (drive_remote sequences,
20 fps, capsule overlay, pelvis/head/foot pop metrics; `probe` arg
for capsule/clip numbers). Frames `out/tpv-audit-b/frames/` (1,204
before). Locked architecture kept: TPV discrete clips +
BlendSpace2D/mirroring, no OMNI pack, no FPV changes.

## Rendered before (pelvis m, max pelvis delta/frame @20 fps)

| segment | pelvis range | max Δ/frame | read |
|---|---|---|---|
| idle 3 s | 0.89–0.90 | 0.000 | clean loop, hold pose |
| crouch enter/walk omni/exit | 0.42–0.89 | 0.094 (exit) | 8-way gaits read; exit spike |
| prone enter/crawl omni/exit | 0.14–0.90 | 0.125 (exit) | crawl fwd/back/strafe read |
| crouch→prone→crouch | 0.15–0.90 | 0.108 | prone→crouch overshoots to standing |
| dive→prone→stand | 0.15–1.12* | 0.235 @landing | body pops upright, then lies down |
| dive→stand recover | 0.26–1.12* | 0.231 | recover clip start mismatch |
| mantle low 0.5 s | — | — | clip cut at 75% |
| mantle container 0.9 s | — | — | standing idle last ~0.23 s of climb |
| omni sprint dirs | 0.78–0.93 | 0.115 | ring/diag/back samples read |
| omni tac dirs | 0.81–0.91 | 0.064 | strafe/back = forward gait glide |
| slide→prone | 0.15–0.91 | 0.283 | push-up exit + entry pop (remote-only path) |

\* includes simulated body lift; delta is the pop evidence.
Foot bone min −0.44 m in prone (bone origin under floor; mesh toes
read on ground in frames — clip-authoring note, not fixed here).

## Defects found (file:line at 26cc020) and fixes

1. **Capsule radius never restored** — `scripts/player_movement.gd`
   `_update_pose_height` wrote height only. Prone/dive/dead height
   0.68 < 2×0.4, so CapsuleShape3D clamped radius 0.4→0.34
   (probed) and standing kept a 0.68 m-wide capsule forever.
   Fix: rewrite `radius = min(0.4, height/2)` every tick.
2. **All bots shared one capsule resource** — `scripts/main.gd`
   `_build_bot_template` packed a non-local CapsuleShape3D;
   instantiate shares it (probed `shared=true`), so one prone bot
   shrank every bot. Fix: `resource_local_to_scene = true`.
3. **Remote capsule never shrank** — `scripts/player_sync.gd`
   `_build_body` 1.8 m forever for crouch/prone/slide/dive.
   Fix: stance-eased capsule in `_drive_from_snapshot`
   (`capsule_height_for_stance`, same heights/rate as local).
4. **Mantle capsule stand height** through the folded climb,
   exceeding the crouch-capsule path-clear envelope
   (`_mantle_path_clear`). Fix: mantle collider = crouch 1.34 m.
5. **Prone entry/exit stand-height pops** —
   `scripts/character_animation.gd` `drive`/`drive_remote` fired
   entry from crouch/dive/slide and exit to crouch/mantle/air.
   Fix: entry only from upright grounded source, exit only to
   upright grounded destination; crouch↔prone cross-morph on
   blends (crouch-enter also suppressed), dive/slide→prone snaps
   prone hold under the fade-out, slide→prone cancels push-up exit,
   DEAD no longer fires entry under the Dead state.
6. **Mantle clip/duration mismatch** — ClimbUp_1m/Mantle_Fresh
   0.667 s at rate 1 vs climbs 0.5/0.65/0.9 s. Fix: TimeScale
   nodes; `play_mantle(tall, warped, duration)` scales clip to
   climb (movement passes `_mantle_duration`, remote defaults med).
7. **Omni tac glide** — tac branch had no direction gate; strafe/
   back tac played the forward gait. Fix: tac only when
   `dir.y > 0.35` (forward/diagonals); strafe/back use directional
   locomotion. Back-sprint also no longer fires forward
   sprint-enter drive steps.
8. **drive_bot state fallthrough** — mantle/dive/air/ladder/
   downed/idle mapped to MOVE. Fix: full state mapping.

## Capsule heights (local = bot = remote after fix)

stand 1.8 (r 0.4) · crouch/mantle 1.34 (r 0.4) · slide 0.9 (r 0.4)
· prone/dive/downed/dead 0.68 (r 0.34), eased 4 m/s, bottom anchored.

## Not fixed / notes

- Prone foot bone origin −0.44 m (clip data; visual toes on ground).
- Dive clip 0.800 s vs WZ_DIVE duration 0.92 s table value.
- Crouch-exit / prone-exit pelvis velocity spikes (0.094/0.125 m
  per 20 fps frame) remain — authored clip timing, no pop cut.
- Idle: fresh idle 2.433 s loop, pelvis stable 0.89–0.90, clean.

## After render (same tool, 1,204 frames)

Dive→prone landing pop gone (max Δ 0.173 during the dive clip
itself, was 0.235 at the landing frame; body stays prone through
the hold). Crouch→prone→crouch max Δ 0.094 (crouch exit, was
0.108 at prone→crouch) and no standing overshoot. Omni tac
strafe/back now directional gaits. Remote mantle still defaults
to the 0.65 s med timescale (ledge height is not replicated);
local/bot mantle scales to the real climb duration. Slide entry
pelvis drop 0.286/frame remains (authored clip, fade-in 0.08).

## Tests

`test/test_tpv_anim_audit_b_dec24.gd` — 13/13 passed (41 asserts).
Related suites after fix vs identical baseline at 26cc020 (stash
comparison): fresh_prone 5/5, crouch_turn 8/8, mantle_motion_warp
4/4; movement_gaps 19/23, bot_packed_anim 1/3,
input_state_machine 15/20, anim 7/10 — same counts before and
after (pre-existing failures at origin/main, not regressions).
