# OMNI rebuild integration (Patrick 2026-12-16)

Source: `OMNI_Animation_Rebuild_Pack.zip` per its `AGENT_HANDOFF.md`.
`assets/characters/character-ual-omni-fresh.glb` (77 clips, 65-joint
UAL rig, 23 channels/clip: 22 body joints + pelvis translation, no
fingers/twist) is built by `tools/build_omni_library.gd` (direct GLB
parse, `_Loop` stripped to Godot import naming) into
`assets/characters/omni_library.res`, loaded in
`scripts/character_animation.gd` as namespace `omni` plus grip-fixed
`omnifix` copies (both arms grip pose for locomotion/ADS/tac/crouch/
jump/land/transitions; right arm only for slide so the left hand
plants; authored arms for dive/prone; mantle grip-fixed so the
rifle stays in hands). The source GLB +
manifest are excluded from the APK export; runtime loads the `.res`.

## Wiring (every clip)

- Locomotion BlendSpace2D: `OMNI_Combat_Idle` centre, 8-way
  walk (r=1.2) / run (r=2.6) / sprint (r=3.6) rings.
  `BlendEngine.blended_native_2d` keeps the old measured native cap
  (2.51 fwd) so step-match rate plants the short-stride feet.
- ADS BlendSpace2D: combat idle centre + `OMNI_ADS_Walk_*` 4-way
  (diagonals triangulate). Tac branch: `OMNI_Tactical_Sprint`.
- Crouch BlendSpace2D: `OMNI_Crouch_Idle` + `OMNI_Crouch_Move_*`
  4-way; `OMNI_Crouch_Enter/Exit` OneShots.
- Prone BlendSpace2D: `OMNI_Prone_Idle` + `OMNI_Prone_Crawl_*`
  4-way; stand↔prone `OMNI_Stand_To_Prone`/`OMNI_Prone_To_Stand`,
  crouch↔prone `OMNI_Prone_Enter`/`OMNI_Prone_Exit` (selected by
  neighbouring pose, local + remote).
- Slide: directional `OMNI_Slide_Start_*/Slide_*/Slide_Exit_*`
  (Forward/Left/Right/Backward, quadrant from body-local move dir;
  body keeps camera facing so the clip carries direction) +
  `OMNI_Slide_Cancel_To_Stand` on fast exit.
- Dive: directional `OMNI_Dive_*`; recover uses `OMNI_Prone_Exit`.
- Jump: `OMNI_Jump_Start` / `OMNI_Jump_Air` / `OMNI_Jump_Land` /
  `OMNI_Hard_Land`; `OMNI_Fall_Air` on long descent.
- Sprint transitions: `OMNI_Sprint_Start`, `OMNI_Sprint_Stop_*`;
  pivots `OMNI_Pivot_*_90/180` (also run-pivot + turn-in-place).
- Mantle: `OMNI_Mantle_Low`.

Grip QA: OMNI spine twist puts the foregrip ~0.31 m beyond
left-arm reach in ADS/walk, so the existing aim-hold upper-body
layer runs at full amount in carry states (TPS palm/wrist contact
test 6/6); OMNI legs/pelvis drive locomotion, arm swing is
suppressed in carry. Slide/dive/prone keep authored arms.

Preserved: UAL skeleton/mesh/attachments, HandIKDriver, TwistDriver,
AdditiveDriver, weapon grip, fire/reload/swap/knife/grenade/hit
action clips, multiplayer drive paths (local/remote/bot share the
same core). Old movement families remain only as missing-library
fallbacks.

## Honest QA notes

Programmatic clips: stride is short (sprint foot Z range 0.57 m /
0.62 s), crouch-move foot travel ~0.06 m, dive reads hunched rather
than extended, prone crawl is low and plausible. Rendered proof:
`tools/omni_showcase.tscn` → `out/omni-pack/` (raw authored-arms
subset + all 77 grip-fixed). Not BO6-quality; foot planting at game
speeds still needs curve polish. Tests: `test/test_omni_pack.gd`.
