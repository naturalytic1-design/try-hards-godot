# CoD VM + Modular Part-Rig — Report (2026-12-12)

Branch `cod-vm-modular` from `cod-vm` ab8b3b2 (Patrick 20:50 WAT:
"CoD variant it is"). Worktree `~/workspace/try-hards-codvm-modular`.

## What cod-vm already had (not duplicated)
- SubViewport layer-2 renderer: CanvasLayer 5 > SubViewportContainer
  (full rect, stretch, mouse ignore) > SubViewport (transparent,
  UPDATE_ALWAYS, handle_input_locally false) > ViewModelCamera
  (FOV 52 hip / 45 ADS, near 0.01, cull layer 2 only).
- `ViewmodelController`: externally driven spring sway/inertia
  (Hooke 180/18), strafe roll 3°, figure-8 bob freq 11 amp
  (0.008, 0.01), ADS lerp speed 12, recoil impulse API, stance
  poses (sprint/tac-sprint/slide/crouch/prone), viewport sync,
  VM camera = main camera transform.
- AK74U external rig (BURNER CC-BY) as the only weapon, hip
  (0.09,-0.12,-0.10) rot (2.5,5.5,-3), ADS (0.03,-0.16,-0.10),
  no crosshair in ADS, Garbaj 13-state -> StanceState mapping,
  package com.tryhards.codvm.

## What was added
- Modular part-rig inside the same pivot/controller: DJMaesen arms
  reusable across weapons; CAR-15 (MP5 slot), Madson D9 (Glock
  slot), Colt 1911 as part kits at measured hardpoints; attachment
  slots optic/muzzle/foregrip/laser. AK slot keeps the AK74U rig
  untouched. Weapon switch routes clips (draw/shot/reload/
  reload_full/inspect) and per-rig hip/ADS framing; stance/spring/
  bob/recoil shared. Adding a weapon = part kit + pose targets +
  GunData, no code changes.
- Grip diagnostic fixes on OUR rig only: GunParts under
  BoneAttachment3D (bone `R_wrist_027`) + `WeaponGripOffset`
  (offset node transformed in code, never skeleton bones —
  `set_bone_pose_*` appears only in a comment); left arm
  SkeletonIK3D `L_arm_02 -> L_wrist_04` targeting
  `LeftHandGripMarker` on the handguard (palm up/inward), right arm
  SkeletonIK3D `R_arm_025 -> R_wrist_027`. Finger bones driven by
  AnimationPlayer rotation tracks baked at build from Blender
  pose data. Arms true scale 0.0100, no shoulder dislocation.
- Attachment swap demo: CAR-15 optic off/on is a real separable
  part (stills 10/11, OPTIC_OFF/ON true). Muzzle/foregrip/laser
  slots record state + expose slot positions; no fake meshes.
  Other guns have no separable optic mesh, swap returns false.
- Main APK identity restored: com.tryhards.game / "Try Hards"
  (export_presets.cfg + tools/verify_apk.sh).

## What we had been doing wrong (diagnostic)
1. No BoneAttachment/WeaponGripOffset — gun sat under the rig root,
   hands solved onto it.
2. Code rotated skeleton bones every frame (custom two-bone solver,
   dorsal roll, wrist pin, finger curl) — candy-wrapper twist.
3. Shoulders dislocated in code (0.80x arms, shifted origins);
   left target ~0.72 m from shoulder vs ~0.36 m arm.
4. No SkeletonIK3D.
5. Hip centred/too far/small in earlier tuning.

## Exact DJMaesen bone names (50)
`_rootJoint, chest_01, L_arm_02, L_elbow_03, L_wrist_04,
L_thumb1_05, L_thumb2_06, L_thumb3_07, L_thumb4_08, L_point1_09,
L_point2_00, L_point3_010, L_point4_011, L_middle1_012,
L_middle2_013, L_middle3_014, L_middle4_015, L_palm_016,
L_ring1_017, L_ring2_018, L_ring3_019, L_ring4_020, L_pink1_021,
L_pink2_022, L_pink3_023, L_pink4_024, R_arm_025, R_elbow_026,
R_wrist_027, R_thumb1_028, R_thumb2_029, R_thumb3_030,
R_thumb4_031, R_point1_032, R_point2_033, R_point3_034,
R_point4_035, R_middle1_036, R_middle2_037, R_middle3_038,
R_middle4_039, R_palm_040, R_ring1_041, R_ring2_042, R_ring3_043,
R_ring4_044, R_pink1_045, R_pink2_046, R_pink3_047, R_pink4_048`

## Framing measurements (1280x720 capture, real CodVmVariant)
- Modular hip pivot (0.09,-0.12,-0.10) rot 0; rig 0.12 m forward
  of pivot, grip at z=-0.22 (literal grip z=-0.10 clips near
  plane, measured earlier). Pistols hip z=-0.20 pivot.
- CAR-15 hip: sight px from centre (224.3,-144.1), muzzle
  (89.8,17.7), barrel axis line ~1.2 px from crosshair (earlier
  same-geometry measure), palm errors (0.077, 0.032) mm.
  Stock past right edge, wrist cuff off-screen bottom-right.
  Gun height fraction 0.897 (dark-pixel bbox) vs AK74U hip 0.653;
  earlier centred tuning width fraction 0.297 -> diagnostic hip
  0.623 (same bbox method, prior backdrop).
- CAR-15 ADS pivot (0,-0.178,-0.16): sight px (-0.8,-2.7),
  dist 2.8 px, no crosshair. Palm errors (0.098, 0.031) mm.
- D9 hip sight (200.4,-127.7) px, muzzle (136.8,-53.6);
  D9 ADS sight dist 0.58 px, no crosshair.
- 1911 hip sight (222.2,-141.0) px, muzzle (136.6,-55.0).
- Wall clip 0.3 m: gun/hands render over wall face (still 15),
  SubViewport layer isolation holds. No near-plane polygon
  clipping seen in stills; stock/cuff exit frame edges by design.
- Preview: codvm-modular-preview.mp4, 21.6 s, 1280x720, 15 fps,
  724,036 B. Stills 01-18 viewed frame by frame: AK74U hip,
  CAR-15 hip/sway/strafe-bob/walk-bob/ADS/ADS-fire/tactical
  reload/empty rack/optic off/on/sprint/slide/crouch/wallclip,
  D9 hip/ADS, 1911 hip.

## Contact / anatomy (probe, run-clip phase)
- Palm errors idle (0.068, 0.063) mm; run (0.080, 0.084) mm after
  right-IK magnet off (magnet pulled wrist 6.5 mm off grip).
- Mesh contact: tactical left palm->magazine and empty right
  palm->charging handle pass in test_fpv_bs_rig (min <4 mm,
  patch >9); probe charge min 0.98 mm, patch_5mm 17.
- Anatomy: L wrist bend 46.3° (rule 45-65 hit), L elbow interior
  110.3° (105-125 hit), R elbow 35.1° (40-55 near miss),
  R wrist bend 101.6° (75-90 miss).
- Hold rules: hip centreline +90 mm (rule +60..70, diagnostic
  supersedes), pitch/yaw/roll 0 hit; ADS no rotation hit, delta
  differs from AK74U-derived; idle bob 1.5 mm (<=2.2 hit);
  recoil +25 mm z impulse spring (rule +29 mm, close);
  reload roll/mag-in-hand/rack present; finger wrap/thumb
  opposition/knuckle offsets UNVERIFIED fresh (Phase 4 numbers do
  not carry over after scale/IK change).

## Tests
- test_fpv_bs_rig: 8/8 passed, 90 asserts (hierarchy, IK bones,
  hip barrel line <5 px, ADS sight centre, palm/index, tactical +
  empty reload mesh contact).
- test_gun + test_viewmodel_draw_swap + test_viewmodel_states:
  14 pass / 15 fail — identical on cod-vm base ab8b3b2
  (pre-existing, old TryHardsViewmodel expectations).

## APK
- out/try-hards.apk: 62,225,419 B, MD5
  83999b6368d9ea32e5757d09786f7dec, package com.tryhards.game,
  verify PASS. Deviations: debug signing, minSdk 24 (prebuilt
  template; Gradle blocked in sandbox), targetSdk 36, arm64 only.
- Uploaded to Drive as try-hards-codvm-modular.apk; anyone-with-
  link sharing approval timed out, so the link is NOT yet public —
  needs Patrick's approval tap. Not phone-tested.

## Honest gaps
- D9/1911 hands large in frame; 1911 mag not separable (merged
  mesh), D9 slide not separable; finger tracks CAR-15-based,
  trigger fit on pistols approximate.
- Muzzle/foregrip/laser attachments are slots/state only.
- SkeletonIK target_node unused (paths don't apply on this scaled
  rig, probe-verified); ik.target driven from markers each solve,
  start(true) renewed per solve.
- Main camera cull mask excludes layer 2, not literally layer-1
  only. Movement polling fallback remains in old viewmodel.gd;
  CoD variant is externally driven.
- Empty-rack still caught late phase; rack motion is in video +
  mesh-contact test.
