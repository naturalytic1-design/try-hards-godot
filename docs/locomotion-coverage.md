# Locomotion coverage matrix (2026-12-15)

Audit against the Animation Shopee locomotion-set checklist (Patrick
2026-12-15). Every number measured on the real UAL rig by
`tools/locomotion_coverage_probe.gd` (stance-foot contact speed,
pelvis travel, first/last pose). No packs bought, no placeholders.

## Root motion vs controller

All locomotion clips are **in-place**: pelvis XZ travel ≤0.002 m per
clip. Controller supplies travel; clips supply gait. No double
movement. Step-match rate = ground speed / clip native plants the
stance foot.

## Coverage

| State | Clip (actual) | Native m/s | Status |
|---|---|---|---|
| Idle | kevin_military_idle + HoldBlend | 0 | ✅ loop pose gap 0.0° |
| Start (idle→move) | — no start clip in any library | — | ⚠️ smooth-damp blend + motion-matching trajectory prediction |
| Walk cycle | bs_walk (aim walk) | 0.87 | ✅ |
| Run/sprint cycle | bs_rifle_run | 2.51 | ✅ loop wraps clean (pose at t=dur = t=0) |
| Tac sprint | bs_rifle_run (TacBlend) | 2.51 | ✅ rate now speed/2.51 |
| Stop | — no stop clip in any library | — | ⚠️ smooth-damp + stride warp |
| Turn in place | bs_turn_left / bs_turn_right45 | stepping | ✅ **wired 2026-12-15** (was banked); fires on fast idle yaw |
| Turn while moving | BlendSpace2D + orientation warp + banking lean | — | ✅ |
| Strafe L/R | bs_strafe_left / right | 1.25 / 0.66 | ✅ BS family (Kevin strafe removed: family mix + slide) |
| Strafe fast L/R | bs_strafe_run_left / right | 2.38 / 2.75 | ✅ points repositioned to measured natives |
| Backpedal | bs_walk_back | 1.00 | ✅ |
| Backpedal fast | bs_run_back | 2.17 | ✅ **wired 2026-12-15** (was banked) |
| ADS walk/strafe/back | bs_walk / strafe / walk_back (aim family) | 0.97 pt | ✅ rate cap raised 2.4→2.8 |
| Crouch idle/walk | Crouch_Idle / Crouch_Fwd | 0 / 0.71 | ✅ rate cap 2.0→2.8; crouch strafe/back ❌ no clips (1D branch) |
| Prone | LayToIdle reversed entry + held lie | — | ⚠️ prone crawl ❌ no clip anywhere |
| Slide | Slide_Start/Hold/Exit 3-phase | — | ✅ |
| Jump | JumpFixed hold (+Jump_Start/Land grip-fixed, banked) | — | ✅ airborne hold; land clip not wired |
| Dive/mantle/ladder | rifle/dive, ClimbUp_1m, ladder_up/down | — | ✅ |
| Death/respawn | Death01 → LayToIdle get-up | — | ✅ no lying↔standing crossfade |
| Hit reaction | bs_hit_reaction + additive flinch | — | ✅ |

## Bug found and fixed: foot slide at game speeds

Blend points sat at UAL ball-bone speeds (Jog 5.88 / Sprint 8.85)
while the substituted Basic Shooter clips' true natives are
0.87–2.51 m/s. Blend vector = body speed (4.8–7.0) with
native = blend magnitude gave rate ≈1.0 — feet slid **2.3 m/s at
walk, 4.5 m/s at tac**. Tac timescale was speed/7 capped 1.5
(3.2 m/s slide). Fix: points at measured natives,
`blended_native_2d` caps at the direction's top native, tac rate =
speed/2.51. Trade-off: cadence rises (rate 1.9 walk / 2.8 tac) —
planted feet over slow legs; game walk speed 4.8 m/s is a sprint
pace and no owned clip is native to it.

## Pose connects

Loop clips wrap cleanly (pose at duration = pose at 0). Cross-clip
first frames differ by phase (walk→run mean 19°) — BlendSpace
`sync=true` phase-aligns cycles; smooth-damp (0.16 s) covers
transitions. Glitch probe after fix: transition max joint step
~22–44°/frame worst bone ball_r (toe flick at high cadence),
pelvis jump ≤0.10 m.

## Remaining gaps (need a source clip, not code)

Start/stop clips, prone crawl, crouch strafe/back, ADS diagonals.
Banked unused: bs_jump (UAL jumpfix preferred), bs_reload (Kevin
reload proven), kevin_run_* (family consistency), Jump_Start/Land.
