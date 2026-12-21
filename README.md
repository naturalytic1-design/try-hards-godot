# Try Hards

Warzone-style mobile FPS: Warzone tryhard movement, CoD-style viewmodel
and grips, PvP-first. Built to run very well on a low-end 2019 phone.

- **Engine:** Godot 4.7.2, Compatibility renderer (`gl_compatibility`,
  desktop and mobile), ETC2/ASTC texture compression.
- **Platform:** Android ARM64, landscape, package `com.tryhards.game`,
  target SDK 36.
- **External helpers: read [`BRIEF-FOR-OTHER-AI.md`](BRIEF-FOR-OTHER-AI.md)
  first.** Networking: [`INTEGRATION_NET.md`](INTEGRATION_NET.md).
  Credits and licences: `CREDITS.md`.

## Controls

Touch-first: left-thumb joystick to move, right-thumb drag to aim.

- **Sprint:** tap the sprint button to toggle it on or off.
- **Slide:** press crouch while running.
- **Dive:** triple-tap jump.
- **Mantle:** jump + forward at a ledge.
- ADS, fire, reload, swap, melee, grenade/equipment and lean buttons
  round out the HUD; layout is customisable (drag/resize/reset, saved).

## Architecture

- **Movement** (`scripts/player_movement.gd`): state machine
  (idle/walk/sprint/tac sprint/crouch/slide/prone/air/mantle/ladder)
  driven by an `InputFrame`, so touch, bots and netcode feed the same
  path. Movement values are ours and stay ours.
- **Third-person body** (`scripts/character_animation.gd`): real
  discrete clips in a BlendTree — BlendSpace2D locomotion (strafe ×
  forward) with mirrored samples, upper-body weapon layers over
  locomotion. Fresh Blender-keyed locomotion clips (sprint, tac sprint,
  crouch, slide, prone, jump) anchor the gaits.
- **Viewmodel / FPV** (`scripts/cod_vm_variant.gd`,
  `scripts/viewmodel_controller.gd`, `scripts/fpv_bs_rig.gd`): CoD-style
  separate SubViewport with its own camera on layer 2 — **FOV 56 hip /
  50 ADS**, independent of the world camera FOV. No ADS crosshair; the
  iron sight / optic is the aim point.
- **Procedural FPV pose system** (`scripts/weapon_pose_system.gd`): one
  neutral base pose per weapon class; every FPV state is derived
  procedurally from per-weapon data — critically damped spring sway,
  stride bob, breathing, strafe tilt, ADS, hip-fire, tac sprint and
  recoil. Shared code, per-weapon data; a gun contributes data only.
  Authored clips are reserved for reload / inspect / swap / melee
  OneShots layered over the derived base.
- **Recoil** (`scripts/recoil_curves.gd`, `resources/recoil/`):
  per-weapon Godot `Curve` resources for vertical/horizontal pattern
  and recovery, sampled by one shared system.
- **Action cancels** (`scripts/action_cancel.gd`): one explicit
  cancel/interrupt priority table for weapon × movement actions. New
  weapon classes inherit the table; they add no cancel logic of their
  own.
- **Grips:** each gun has its own authored grip
  (`resources/fpv_hand_poses_*.json`); a grip is never shared across
  guns. The AK74U grip is the reference standard.
- **Guns:** 17 GunData guns — AK (mega-ak base), MP5, Glock, Colt
  1911, pump/mag/semi shotguns, chassis/wood snipers + marksman,
  GPMG + bullpup/classic/folding SMGs, Mega AR, short carbine,
  service pistol — Mega low5k black, procedural-first; plus
  CAR-15/MP5A5/Madson D9 viewmodels. AK74U rig is the empty-rig
  fallback; its authored grip stays the reference.
- **Gun asset standard:** black guns, under 5k triangles, bake-first —
  detail is baked into textures rather than carried as geometry.
- **Map:** own Shipment-style container map; lobby and loading screen
  in front of the match.
- **Bots:** practice opponents on the same InputFrame path, with
  Blood Strike-style hitboxes, thin tracers, per-gun sounds, minimap /
  ping and a pulsing X hitmarker.
- **Networking:** LAN PvP over ENet — see `INTEGRATION_NET.md`.
- **Performance:** baked sun and baked ambient/AO, merged static
  geometry, pooled tracers/effects, adaptive quality tiers. The
  2019-phone floor governs every budget.

## Build and test

```sh
export GODOT=~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
export ANDROID_HOME=~/workspace/tools/android-sdk
export JAVA_HOME=~/workspace/tools/jdk17/jdk-17.0.21.1+2

# Tests (GUT, headless)
$GODOT --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
  -gjunit_xml_file=res://test/junit.xml -gexit

# Android export (preset "Android" in export_presets.cfg)
$GODOT --headless --export-release "Android" ./out/try-hards.apk
bash tools/verify_apk.sh ./out/try-hards.apk
```

## Layout

- `scripts/` — the game, wired in code from `main.gd`.
- `resources/` — gun data, recoil curves, hand-pose data.
- `assets/` — models, characters, viewmodel parts.
- `test/` — GUT logic tests.
- `tools/` — build, capture and verification tooling.
- `docs/` — subsystem notes.

## Standards

- Godot only. Clean-room: study mechanisms from other shooters, never
  copy their code, art, audio or animation.
- No placeholders, ever — real assets only, licences checked and
  credited in `CREDITS.md`.
- Verify by rendering and viewing frames, not by code or numbers alone.
- Outside assets are subordinate dressing: they are accepted only when
  they preserve movement, gun feel, readability and performance.
