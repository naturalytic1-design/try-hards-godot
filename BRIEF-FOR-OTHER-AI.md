# Try Hards — brief for external help (updated 2026-12-13)

Warzone-style mobile FPS in **Godot 4.7.2**, Android ARM64 landscape,
package `com.tryhards.game`, minSdk 24 / targetSdk 36, gl_compatibility
renderer, 60 fps target on a low-end 2019 phone. This `main` is the current
game (synced from branch `cod-vm-modular`, commit `e541a9b`).

## Current architecture

- **Movement:** Garbaj FPS controller core (MIT, credited), 13-state movement
  (walk/sprint/tac sprint/crouch/prone/slide/jump…), InputFrame-driven so
  bots and (future) netcode feed the same path. Touch joystick + drag aim.
- **Viewmodel (FPV):** CoD-style separate SubViewport + ViewModelCamera
  (layer 2, FOV 52 hip / 45 ADS), spring sway/inertia (Hooke, stiffness 180,
  damping 18), figure-8 bob, stance poses (sprint/tac/slide/crouch/prone),
  per-shot recoil impulse, no crosshair in ADS (iron sight / optic instead).
  Externally driven: player passes look_delta / move_input / is_aiming.
  See `docs/COD-VM-INTEGRATION.md`.
- **Modular weapons inside the viewmodel:** DJMaesen arms (CC-BY) reusable
  across guns; gun part kits with attachment slots (optic/muzzle/foregrip/
  laser); weapon under `BoneAttachment3D` (right wrist) + `WeaponGripOffset`
  (rotate the offset, never skeleton bones in code); left-hand
  `SkeletonIK3D` to a foregrip marker.
- **Per-weapon authored grips:** CAR-15, Madson D9 and Colt 1911 each have
  their own Blender-authored hand poses (`blender/fpv/author_hands.py`,
  `resources/fpv_hand_poses_*.json`) — one grip is never reused across guns.
  AK74U is an external authored rig (BURNER, CC-BY) kept untouched.
  Guns in game: CAR-15, AK74U, Madson D9, Colt 1911.
- **Third-person character:** Quaternius UAL rig (CC0, 65 bones) +
  Kevin Iglesias Human Soldier Animations FREE rifle clips (royalty-free
  commercial, credited in `CREDITS.md`) retargeted onto UAL
  (`tools/retarget_kevin_ual.gd`): military idle, assault-rifle
  aim/shoot/reload, run strafe L/R, tac-sprint gait, upper-body rifle-hold
  layer over locomotion. 2D aim offset (yaw+pitch, spine-up), additive
  recoil, reload notifies (mag_released / mag_seated).
  See `docs/tps-weapon-placement.md`, `docs/ue5-principles-audit.md`.
- **Map:** neon arena (neosearch, CC-BY), 46×22 m, 8 spawns.
- **Game flow:** home menu, loadout screen with DEPLOY → training vs bots,
  touch-working settings sliders (sensitivity/FOV, saved live),
  customisable HUD (drag/resize/reset, saved layout), kill feed, K/D,
  5:00 timer, first to 10, respawn + spawn protection.
- **Startup:** animation libraries are binary `.res` (text `.tres` parsing
  cost ~4.7 s); bot spawns staggered.

## Known faults / where help is wanted

1. **Prone crawl clip missing** — prone entry leans diagonally, held lie
   only, no crawl. No free clip found yet.
2. **ADS walk** — no aim-walk clip; legs stay in aim stance, feet slide.
3. **Tac sprint carry** — gun diagonal across chest, not raised-gun
   Warzone-style tac sprint.
4. **Viewmodel framing** — hip should read lower/right-aligned, natural
   perspective, grounded not floating; ADS raises to centre. Tuning in
   progress (pivot/framing only, grips must not be spoilt).
5. **Triangle budgets over:** AK74U rig ~69k tris (needs rig-safe
   decimation, e.g. gltfpack — Blender decimation broke armature scale),
   CAR-15 ~21.8k vs 8k budget, arms 7.2k vs 6k.
6. Debug-signed only (release keystore needed for Play Store); minSdk 24
   shipped vs 26 intended; live two-phone LAN unproven; battle royale
   loop not built (last by design).

## Rules that matter

- **No placeholders, ever.** Real assets only, licences checked + credited
  in `CREDITS.md`. Clean-room: never copy CODM/Warzone/Blood Strike code,
  art, audio or animation — study mechanisms only.
- Verify by rendering and viewing frames, not by code/numbers alone.
- Keep downloads/encodes small (mobile data matters).
