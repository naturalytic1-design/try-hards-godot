# Try Hards — brief for external help (2026-12-21, current `main`)

Warzone-style mobile FPS in **Godot 4.7.2**, Compatibility renderer
(`gl_compatibility` desktop + mobile), Android ARM64 landscape, package
`com.tryhards.game`, target SDK 36. Core identity: Warzone tryhard
movement, CoD viewmodel/grips, PvP-first, running very well on a
low-end 2019 phone. This file describes architecture and standards
only; the code on `main` is the source of truth.

## Controls (locked)

- **Sprint:** tap-toggle.
- **Slide:** crouch while running.
- **Dive:** triple-tap jump.
- **Mantle:** jump + forward at a ledge.
- Touch joystick + drag aim; customisable HUD layout; button modes and
  sensitivity curves in settings.

## Architecture

- **Movement** (`scripts/player_movement.gd`): state machine
  (idle/walk/sprint/tac sprint/crouch/slide/prone/air/mantle/ladder)
  with an explicit transition table, driven by `InputFrame`
  (`scripts/input_frame.gd`) so touch, bots and netcode share one path.
  Movement values are ours.
- **Third-person body** (`scripts/character_animation.gd`): real
  discrete clips + BlendSpace2D locomotion (strafe × forward) with
  mirrored samples in a BlendTree; upper-body weapon layers over
  locomotion. Fresh Blender-keyed locomotion (sprint, tac sprint,
  crouch, slide, prone, jump) anchors the gaits — one animation at a
  time, keyframed in Blender, judged from rendered contact sheets.
- **Viewmodel / FPV** (`scripts/cod_vm_variant.gd`,
  `scripts/viewmodel_controller.gd`, `scripts/fpv_bs_rig.gd`): CoD
  SubViewport variant — separate transparent SubViewport, own camera on
  layer 2, **FOV 56 hip / 50 ADS** (`hip_viewmodel_fov` /
  `ads_viewmodel_fov`), independent of world FOV. No ADS crosshair.
- **Procedural FPV** (`scripts/weapon_pose_system.gd`): one neutral
  base pose per weapon class; idle breathing, look sway, strafe tilt,
  stride bob, ADS, hip-fire, tac sprint and recoil are all derived
  procedurally from per-weapon data (base/ADS pose, sway/bob/breathing
  scales, strafe gain, recoil Curve + decay, sprint/hip-fire offsets).
  Sway is a critically damped spring (analytic step, frame-rate
  independent). Shared code + per-weapon data — a gun contributes data
  only, never its own pose code. Authored clips are only for
  reload / inspect / swap / melee OneShots, layered over the derived
  base through a zero-endpoint-velocity envelope.
- **Recoil** (`scripts/recoil_curves.gd`, `resources/recoil/`):
  per-weapon Godot `Curve` resources (vertical pattern, horizontal
  pattern, recovery) sampled by one shared system.
- **Cancel table** (`scripts/action_cancel.gd`): the one explicit
  cancel/interrupt priority table for weapon × movement actions —
  priority scale plus a CANCELS matrix (e.g. slide keeps ADS/fire,
  tac sprint cancels reload, swap is the hard reset). Body-state order
  comes from `WZAnimationProfile`; the table calls it, never forks it.
  New weapon classes inherit this table and add no cancel logic.
- **Grips:** each gun its own authored grip
  (`resources/fpv_hand_poses_car15.json`, `_mega_ak`, `_mp5a5`,
  `_madson_d9`, `_colt_1911`, `_pump_shotgun`, `_mag_shotgun`,
  `_semi_shotgun`); never one shared pose. The AK74U grip is
  the do-not-alter reference standard.
- **Guns:** CAR-15, AK74U, MP5A5, Madson D9, Colt 1911, pump / mag /
  semi shotguns (viewmodel ids `car15`, `mega_ak`, `mp5a5`,
  `madson_d9`, `colt_1911`, `pump_shotgun`, `mag_shotgun`,
  `semi_shotgun`). Shotguns: per-pellet damage + cone in GunData,
  pump cycle OneShot, tube shell-by-shell reload (fire interrupts),
  all cancels through the one ActionCancel table.
- **Gun asset standard:** black guns, under 5k triangles, bake-first —
  surface detail lives in baked textures, geometry stays lean.
- **Map / flow:** own Shipment-style container map, lobby + loading
  screen, loadout → match; bots for practice, LAN for PvP
  (`INTEGRATION_NET.md`).
- **Combat feel:** Blood Strike-style hitboxes, thin tracers, per-gun
  sounds, minimap/ping, pulsing X hitmarker, health regen / armour
  plates / bleeding, suppression, melee/grenade/equipment, ragdoll
  death + killcam, audio/graphics settings.
- **Performance:** baked sun, baked ambient/AO, merged static geometry,
  pooled tracers/effects, adaptive quality tiers, ETC2/ASTC textures.
  Budgets are set by the 2019-phone floor.

## Rules that matter

- **No placeholders, ever.** Real assets only; licences checked and
  credited in `CREDITS.md`.
- Clean-room: study mechanisms from Warzone / CoD Mobile / Blood
  Strike; never copy their code, art, audio or animation.
- Outside assets are subordinate dressing — accepted only when they
  preserve movement, gun feel, readability and performance.
- Verify by rendering and viewing frames, not by code/numbers alone.
- Keep downloads/encodes small (mobile data matters).
