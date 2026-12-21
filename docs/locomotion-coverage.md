# Locomotion coverage matrix

Every number measured on the real UAL rig by
`tools/locomotion_coverage_probe.gd` (stance-foot contact speed,
pelvis travel, first/last pose). Clips load from the two shared
animation containers (`assets/characters/shared_ual_libraries.res`
prefixes extra/rifle/kevin/shooter/cinevva/authored/wz/wzfull/
fresh/bs8, and `assets/characters/derived/derived_shared_libraries.res`
grip-fixed libraries) via `scripts/shared_anim_libraries.gd` —
prefix/clip paths are the runtime names below.

## Root motion vs controller

All locomotion clips are **in-place**: pelvis XZ travel ≤0.002 m per
clip. Controller supplies travel; clips supply gait. No double
movement. Step-match rate = ground speed / clip native plants the
stance foot. Blend points sit at measured natives;
`BlendEngine.blended_native_2d` caps at the direction's top native.

## Coverage

| State | Clip (actual) | Native m/s |
|---|---|---|
| Idle | kevin/kevin_military_idle + HoldBlend, fresh/Idle_Fresh | 0 |
| Walk cycle | shooter/bs_walk (aim walk) | 0.87 |
| Run/sprint cycle | shooter/bs_rifle_run; fresh/Sprint_Fresh sprint | 2.51 / 2.96 |
| Tac sprint | fresh/TacSprint_Fresh (bs_rifle_run gait) | 3.42 / 2.51 |
| Sprint enter/stop | wz/WZ_Sprint_Enter, wz/WZ_Sprint_Stop (+L/R, stop-180), wz/walk_to_sprint | — |
| Turn in place | procedural (residual + root correction + spine comp + additive shuffle), 35° threshold, stand + crouch | stepping |
| Turn while moving | BlendSpace2D + orientation warp + banking lean | — |
| Strafe L/R | shooter/bs_strafe_left / right (right mirrored from left) | 1.25 / 1.25 |
| Strafe fast L/R | shooter/bs_strafe_run_left / right (left mirrored from right) | 2.75 / 2.75 |
| Backpedal | shooter/bs_walk_back | 1.00 |
| Backpedal fast | shooter/bs_run_back | 2.17 |
| Walk/run diagonals | bs8 8-dir harvest samples in Locomotion/SprintLocomotion BlendSpace2D | 0.62 components walk; 2.96 sprint ring |
| ADS walk/strafe/back/diagonals | shooter aim family + wz/ads_diagonal_* BlendSpace2D points | 0.97 pt |
| Crouch idle/walk/8-way | fresh/Crouch_Fresh fwd, bs8 crouch 8-dir, cinevva crouch enter/exit | 1.39 fresh; 0.71 stance-contact |
| Prone | fresh/Prone_Idle_Fresh + fresh/Prone_Crawl_Fresh (back = time-reversed, strafe = additive spine roll) | 0.50 |
| Slide | fresh/Slide_Fresh + sustain/recover, bs8 slide 8-dir; baked lean 22–23°, pelvis 0.24 m, skid hand | — |
| Jump | fresh/Jump_InPlace (<2.5 m/s) / fresh/Jump_Running (>2.5 m/s), jump land light/heavy | — |
| Dive/mantle/ladder | rifle/dive + wz/dive_recover, fresh/Mantle_Fresh, rifle/ladder_up/down | — |
| Death/respawn | extra/Death01 → get-up | — |
| Hit reaction | shooter/bs_hit_reaction + additive flinch | — |

## Pose connects

Loop clips wrap cleanly (pose at duration = pose at 0). Cross-clip
first frames differ by phase (walk→run mean 19°) — BlendSpace
`sync=true` phase-aligns cycles; smooth-damp (0.16 s) covers
transitions. Transition max joint step ~22–44°/frame worst bone
ball_r (toe flick at high cadence), pelvis jump ≤0.10 m.

## Interruption standard

Reload/inspect/melee/swap/fire follow the one cancel table
(`scripts/action_cancel.gd`, see docs/oneshot-cancel-priority.md):
reload is interrupted only by swap/tac-sprint/mantle-ladder
lock/death; fire cancels inspect; inspect is refused during any
action. Body OneShots and viewmodel states follow the same
verdicts. Tests: `test/test_anim_interruption.gd`,
`test/test_action_cancel.gd`.
