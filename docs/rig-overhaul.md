# Rig overhaul integration (2026-12-15)

Patrick go-ahead; branch `cod-vm-modular`. UAL 65-bone skeleton, mesh,
fingers, attachments, HandIK, AnimationTree and per-weapon grips are
preserved. Reload clips/timing/interactions are untouched.

## New libraries (shared/cached, no per-spawn rebuild)

- `assets/characters/cinevva_library_ual.res` — 13 Cinevva clips
  retargeted to UAL by `tools/retarget_cinevva_ual.gd` (CC0 source,
  see CREDITS.md): sprint_enter, crouch_enter/exit, crouch 8-way
  gaits (2.0 s loops), jump_start, jump_land. `walk_to_sprint` is
  missing from the Cinevva GLB and is not faked.
- `assets/characters/authored_library_ual.res` — original keyframed
  clips by `tools/author_prone_sprintstop.gd`: prone_crawl
  forward/backward/left/right (loops, right-hand rifle drag, left
  arm alternating), sprint_stop / _left / _right (braking stop with
  lateral step-out).
- Derived `rigfix` library (built once, cached like slidefix/
  jumpfix): crouch gaits recentered onto the Crouch_Idle pelvis XZ
  mean (raw diagonals sat up to 0.24 m off centre), prone
  hold/entry/exit facing +Z like the crawl (the old LayToIdle hold
  was supine head −Z and flipped into the crawl), grip-fixed
  jump start (trimmed to the rising phase) / jump land.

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
  timescale alone. The banked `rifle/tac_sprint` clip's native is
  ~1.1 m/s (2.0 s cycle), so at 7.0 m/s it would slide ~3.7 m/s;
  not used as the gait.

## ADS diagonals

`character-ads-diagonals.glb` holds only `ads_walk_fl/fr` on the
Mixamo rig — no UAL-retargeted, native-measured diagonal clips
exist, and there are no backward diagonals. The Basic Shooter
AdsLocomotion BlendSpace2D (aim idle/fwd/back/strafe-left/right,
phase-synced) already triangulates diagonals; no unverified clips
were filled in. Retargeting the two forward diagonals into the
Basic Shooter family is a possible follow-up.

## Foot/hand slide at game speeds (cap-bound, documented)

- Crouch fwd 2.5 m/s: native .50 × cap 3.2 = 1.6 → slide 0.9 m/s.
- Crouch strafe-left: native .27 × 3.2 = 0.86 → slide 1.64 m/s.
- Prone crawl fwd 2.0 m/s: native .50 × cap 2.6 = 1.3 → slide 0.7 m/s.
Below the caps the rate step-matches exactly.

## Verification

- `test/test_omnimovement_animation.gd` — clips/tracks, blend
  points/directions, recenter, prone facing, sprint latch/variants,
  jump phases, slide arithmetic, remote consistency, tac posture.
- `tools/audit_animation_timeline.gd` — headless timeline audit
  (pop/flip flags) over all sequences.
- `tools/rig_overhaul_showcase.tscn` — rendered sequences
  (front/side/back/3-4) to `out/rig-overhaul/`.

## Remaining

- walk_to_sprint source clip missing (not faked).
- ADS diagonal clips not UAL-verified (see above).
- Slide drop-in pelvis rate ~0.18 m/frame at instant state switch
  (pre-existing; audit threshold is teleport-class 0.22 m/frame).
- Crouch/prone slide at full game speed is cap-bound (above).
