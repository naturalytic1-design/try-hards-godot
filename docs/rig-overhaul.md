# Rig overhaul integration

UAL 65-bone skeleton, mesh,
fingers, attachments, HandIK, AnimationTree and per-weapon grips are
preserved. Reload clips/timing/interactions are untouched.

## Libraries: two shared containers

Runtime clips load from two shared containers, never loose
per-library files: `assets/characters/shared_ual_libraries.res`
(prefixes extra/rifle/kevin/shooter/cinevva/authored/wz/wzfull/
fresh/bs8, each prefix its own AnimationLibrary sub-resource so
colliding clip names keep their content) and
`assets/characters/derived/derived_shared_libraries.res` (baked
grip-fixed libraries by cache key, incl. bs8fix|1). Access is
`scripts/shared_anim_libraries.gd` (`shared_library(prefix)` /
`derived_library(key)`); the same resource instance serves every
caller. Rebuild with `tools/build_shared_anim_libraries.gd` after
any individual library builder; `test/test_shared_anim_libraries.gd`
guards the no-clip-loss manifest. `weapon_library.res` (viewmodel
arms skeleton) stays a separate file.

- `cinevva` — 13 Cinevva clips retargeted to UAL by
  `tools/retarget_cinevva_ual.gd` (CC0 source, see CREDITS.md):
  sprint_enter, crouch_enter/exit, crouch 8-way gaits (2.0 s
  loops), jump_start, jump_land.
- `authored` — original keyframed clips by
  `tools/author_prone_sprintstop.gd`: prone_crawl
  forward/backward/left/right (loops, right-hand rifle drag, left
  arm alternating), sprint_stop / _left / _right (braking stop with
  lateral step-out).
- `fresh` — Blender-keyed base set (14 clips: jump in-place/
  running, bunny hop, slide + sustain/recover, sprint, tac sprint,
  crouch, idle, dive, prone idle/crawl, mantle), neutral low-ready;
  upper-body overrides stay separate layers.
- `bs8` — BlendSpace 8-dir harvest samples (walk/sprint/crouch/
  slide diagonals and sides) with grip-fixed copies in the derived
  container as `bs8fix|1`.
- Derived `rigfix` library: crouch gaits recentered onto the
  Crouch_Idle pelvis XZ mean, prone hold/entry/exit facing +Z like
  the crawl, grip-fixed jump start (trimmed to the rising phase) /
  jump land.

## Wiring (`scripts/character_animation.gd`)

- Crouch: BlendSpace1D → BlendSpace2D 8-way + idle centre,
  x = strafe, y = forward, Vector2 `blend_position` from
  `BlendEngine.blend_position_for_velocity` / `direction_native`
  at measured natives (fwd .50, back .57, left .27, right .21,
  diagonals .48/.49/.50/.54), phase-synced, timescale capped at
  `CROUCH_RATE_MAX` 3.2. Crouch enter/exit OneShots (0.52 s).
- Prone: held pose → BlendSpace2D crawl 4-dir + hold centre,
  driven by local movement direction/speed; remote/bot identical
  via `drive_remote` inputs. Entry/exit 0.9 s pose chain
  stand → crouch → prone, no body flip. Prone timescale cap 2.6.
- Sprint: `SprintTransition` latch — sprint_enter OneShot on
  sprint start, sprint_stop (+left/right by lateral velocity at
  sprint end) on sprint → halt; sprint → walk plays no stop.
- Jump: `JumpPhase` latch — jump_start takeoff → airborne hold →
  jump_land recovery (0.93 s, not instant idle); sprinting out
  blends to locomotion after the dip reads.
- Transients sit below the upper-body action chain
  (fire/reload/swap/knife/grenade) and are cancelled by
  slide/dive/prone/mantle/death, so IK/actions are not overridden.
  Left-hand IK releases during sprint-enter/crouch transitions;
  sprint-stop/land keep both hands on the gun.
- Sprint vs tac: tac keeps the step-matched gait but adds spine
  hunch posture (`AdditiveDriver.set_posture_pitch` 0.16 rad),
  lowered hold (0.35) and raised carry — posture/carry, not
  timescale alone. The fresh tac-sprint gait (native 3.42 m/s,
  baked ~36° lean) carries the state when present.

## ADS diagonals

AdsLocomotion is a BlendSpace2D (aim idle/fwd/back/strafe-left/
right, phase-synced) with authored diagonal points
`wz/ads_diagonal_forward_left/right` and `wz/ads_diagonal_back_
left/right` at (±0.62, 0.62) / (±0.68, −0.68); measured foot travel
is diagonal (x and z both 0.27–0.49 m).

## Foot/hand slide at game speeds (rate-cap standard)

Step-matching is exact below the rate caps; the caps bound cadence
at full game speed:
- Crouch fwd 2.5 m/s: native .50 × cap 3.2 = 1.6.
- Crouch strafe-left: native .27 × 3.2 = 0.86.
- Prone crawl fwd 2.0 m/s: native .50 × cap 2.6 = 1.3.

## Verification

- `test/test_omnimovement_animation.gd` — clips/tracks, blend
  points/directions, recenter, prone facing, sprint latch/variants,
  jump phases, slide arithmetic, remote consistency, tac posture.
- `tools/audit_animation_timeline.gd` — headless timeline audit
  (pop/flip flags) over all sequences.
- `tools/rig_overhaul_showcase.tscn` — rendered sequences
  (front/side/back/3-4) to `out/rig-overhaul/`.

