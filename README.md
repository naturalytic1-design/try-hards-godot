# Try Hards — Godot port

> **Current state (2026-12-13):** this `main` is the live game, synced from
> branch `cod-vm-modular` (`e541a9b`). Godot 4.7.2, CoD-style SubViewport
> spring viewmodel with modular weapon parts and per-weapon authored grips
> (CAR-15 / AK74U / Madson D9 / Colt 1911), Kevin Iglesias free rifle clips
> retargeted onto the UAL third-person rig, neon arena map, loadout →
> training vs bots, touch sliders, customisable HUD. Known faults: prone
> crawl clip missing, ADS-walk feet slide, tac-sprint carry diagonal.
> **External helpers: read [`BRIEF-FOR-OTHER-AI.md`](BRIEF-FOR-OTHER-AI.md)
> first.** Sections below may describe older builds.

**Sprint across a ruined courtyard with a rifle — bots ahead, joystick under your thumb.**

Warzone-style mobile FPS, ported from Unity to **Godot 4.7.2** (the Unity
Personal licence could never be obtained, so the engine changed — see
`.100x/decisions.tsv`). Android ARM64, landscape, package
`com.tryhards.game`, min SDK 24 (26 needs the Gradle build — see Known
gaps), target SDK 36.

![Gameplay — open courtyard, keep ahead, AK in dark gunmetal, HEALTH bar with track, ammo panel (stable copy; every demo run overwrites out/screenshot.png)](out/screenshot-readme.png)

## Play

Menu → **PLAY** → 72 m walled courtyard (the ruined keep Patrick already
approved) with 4 practice bots walking fixed patterns — and shooting back
(5 damage a hit, one shot every 3–4 s). Left thumb: joystick (outer ring
= sprint, past the edge = tac sprint). Right thumb: drag to aim. Buttons:
FIRE (blood red), JUMP, SLIDE, ADS, CROUCH, KNIFE, RLD, SWAP, NADES (hold
to charge). Walk 4.8 / sprint 5.5 / tac sprint 7.0 m/s, slide / dive /
G-slide / mantle / drop shot, AK + MP5 + Glock, knife, grenade, instant
respawn. Hits show a hitmarker (red on a kill) and a tracer; kills count
on the HUD (KILLS).

## One-command build

```sh
# From this folder. Needs: Godot 4.7.2 (tools/godot/), JDK 17, Android SDK
# (tools/android-sdk/ with platform-tools, platforms/android-36,
# build-tools 36.0.0). The sandbox copies live under ~/workspace/tools/
# (the system JDK is gone — use the workspace JDK 17, not /usr/lib/jvm).
export GODOT=~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
export ANDROID_HOME=~/workspace/tools/android-sdk
export JAVA_HOME=~/workspace/tools/jdk17/jdk-17.0.21.1+2

# 1. Tests (GUT, headless) — 53 tests, 249 asserts, all 6 Properties from .100x/project.md.
$GODOT --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
  -gjunit_xml_file=res://test/junit.xml -gexit

# 2. Headless demo + screenshot (Xvfb, software rendering).
xvfb-run -a --server-args="-screen 0 1920x1080x24" \
  $GODOT --path . -- --demo --quit-secs 10 --tick
# Screenshot: out/screenshot.png — overwritten by EVERY demo run, so the
# image above is the stable copy out/screenshot-readme.png. The run ends
# with engine exit-leak ERROR lines (resources still in use at exit);
# that is Godot exit noise, not a game error. The check is SCRIPT ERROR:
# grep the run log for it — it must be empty.

# 3. Android APK (prebuilt export, DEBUG — signs with the debug keystore;
#    a release export fails: no release keystore is configured. Release
#    re-sign is a Ship-stage decision).
$GODOT --headless --export-debug "Android" ./out/try-hards.apk

# 4. Verify the APK (size + MD5, native libs, zipalign 4096 + 16384 with
#    0 BAD, apksigner verify, aapt package/min/target/ABI/orientation).
bash tools/verify_apk.sh ./out/try-hards.apk
```

## Layout

- `scripts/` — the game. `main.gd` wires everything in code (no scene
  files to keep in sync). `player_movement.gd` (omnimovement, slide/dive/
  mantle, stamina), `player_combat.gd` (hitscan, YY swap, knife, grenade),
  `character_animation.gd` (AnimationTree + BlendSpace1D + filtered
  OneShot upper-body layer), `arena_builder.gd` (72 m courtyard),
  `touch_ui.gd` (follow-thumb joystick + HUD), `menu_controller.gd`
  (menu/loading/playing, 60 s asset warm-up safety net, bots one per
  frame),
  `bot_controller.gd` / `bot_spawner.gd` (4 fixed-pattern bots, now with
  return fire), `tracer_pool.gd` (pooled fake tracers, shared player +
  bots), `viewmodel.gd` (procedural gun, recoil, ADS, headbob, muzzle flash),
  `twist_driver.gd` (twist bones), `game_config.gd` (every tunable),
  `weapon_defs.gd` / `weapon_resource.gd` / `feel_preset.gd`.
- `assets/characters/` — the 72-joint rig + 83 clips (Cinevva 44 +
  Mixamo 16 + dive/mantle/transitions/ads-diagonals). The 9 weapon
  clips are retargeted WITHOUT a BoneMap (the weapon GLB already holds
  a Mixamo SmartRig) in `assets/characters/weapon_library.tres` and
  wired as Fire/Reload/Swap/Knife/Grenade OneShots; the ADS locomotion
  clips (ads_idle/ads_walk) run as a second BlendSpace1D behind a
  Blend2. Still unwired: ads_strafe + weapon/tac_sprint (2D branch /
  unmeasured ground speed — next asks).
- `test/` — GUT logic tests (53 tests, 249 asserts, all 6 Properties).
- `tools/` — `measure_clip_speeds.py` (clip ground speeds),
  `merge_animations.gd`, `verify_extra_library.gd`, `verify_apk.sh`.
- `docs/` — `clip-speeds.md`, `clip-inventory.md`.
- `.100x/` — the run record: `project.md` (asks), `STATE.md`,
  `decisions.tsv`, `animation-checklist.md` (every animation research
  item mapped to the piece it feeds).

## Known gaps (do not claim fixed)

- **Phone frame rate is unproven.** The game is built for a 2019 low-end
  phone (Mobile renderer, 60 fps cap, VRAM-compressed textures, ~100
  draw-call budget) but it has only ever run headless under software
  rendering (1–4 fps on llvmpipe, which says nothing about the phone).
  The real frame-rate proof is Patrick's phone test.
- **minSdk is 24 in the current APK, not 26.** The prebuilt export
  template defaults to 24; fixing it needs the Gradle-build export path.
  The Gradle build was attempted in Stage 7 and is BLOCKED in this
  sandbox: the Gradle daemon dies on start ("Could not receive a message
  from the daemon" — it removes itself from its registry 10 s after
  starting; Java's user.home is /root, not $HOME, so its config lives in
  /root/.gradle) and the distribution download fails through the proxy
  (Java SSL; the fix is a pre-downloaded zip + a file:// distributionUrl).
  See `.100x/decisions.tsv` (Stage 7) for the full diagnosis. A Codespace
  build (or a machine with more free RAM) is the way to get minSdk 26.
- Dummies on the east wall are visual targets (no damage handler yet);
  the bots are the shootable targets.
- IAP (GodotGooglePlayBilling) is deferred — it forces the Gradle-build
  export path, decided before wiring billing.
- Install-and-open proof is Patrick's phone test + the headless run +
  APK structural verification (no emulator in the sandbox).
- GitHub repo `naturalytic1-design/try-hards-godot` exists (private,
  created 2026-12-03) but the push is blocked on auth — no `gh` login,
  no token in the sandbox. Unblockers: a PAT from Patrick, or a browser
  device-flow login for `gh`. The Codespace build waits on the push.

## Rules

- Godot only. No Unity, no CODM code/art/animation copied (clean-room
  study only). Free only. No sound while testing.
- Every number in the game comes from the Unity v4 reference, the
  movement spec, or a measured clip — never invented.
