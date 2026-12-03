# Try Hards — Godot port

Warzone-style mobile FPS, ported from Unity to **Godot 4.7.2** (the Unity
Personal licence could never be obtained, so the engine changed — see
`.100x/decisions.tsv`). Android ARM64, landscape, package
`com.tryhards.game`, min SDK 26, target SDK 36. Runs on a 2019 low-end
phone (Mobile renderer, 60 fps cap, VRAM-compressed textures).

## Play

Menu → **PLAY** → 72 m walled courtyard (the ruined keep Patrick already
approved) with 4 practice bots walking fixed patterns. Left thumb:
joystick (outer ring = sprint, past the edge = tac sprint). Right thumb:
drag to aim. Buttons: FIRE (blood red), JUMP, SLIDE, ADS, CROUCH, KNIFE,
RLD, SWAP, NADES (hold to charge). Walk 4.8 / sprint 5.5 / tac sprint
7.0 m/s, slide / dive / G-slide / mantle / drop shot, AK + MP5 + Glock,
knife, grenade, instant respawn.

## One-command build

```sh
# From this folder. Needs: Godot 4.7.2 (tools/godot/), JDK 17, Android SDK
# (tools/android-sdk/ with platform-tools, platforms/android-36,
# build-tools 36.0.0). The sandbox copies live under ~/workspace/tools/.
export GODOT=~/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
export ANDROID_HOME=~/workspace/tools/android-sdk
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64

# 1. Tests (GUT, headless) — 14 tests, all 6 Properties from .100x/project.md.
$GODOT --headless -d -s addons/gut/gut_cmdln.gd -gdir=res://test \
  -gjunit_xml_file=res://test/junit.xml -gexit

# 2. Headless demo + screenshot (Xvfb, software rendering).
xvfb-run -a --server-args="-screen 0 1920x1080x24" \
  $GODOT --path . -- --demo --quit-secs 10 --tick
# Screenshot: out/screenshot.png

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
  (menu/loading/playing, 5 s asset timeout, bots one per frame),
  `bot_controller.gd` / `bot_spawner.gd` (4 fixed-pattern bots),
  `viewmodel.gd` (procedural gun, recoil, ADS, headbob, muzzle flash),
  `twist_driver.gd` (twist bones), `game_config.gd` (every tunable),
  `weapon_defs.gd` / `weapon_resource.gd` / `feel_preset.gd`.
- `assets/characters/` — the 72-joint rig + 83 clips (Cinevva 44 +
  Mixamo 16 + dive/mantle/transitions/ads-diagonals; weapon-clips 9 are
  on a different skeleton and need a BoneMap retarget — still open).
  `extra_library.tres` is the merged library (tools/merge_animations.gd).
- `test/` — GUT logic tests (14 tests, 34 asserts).
- `tools/` — `measure_clip_speeds.py` (clip ground speeds),
  `merge_animations.gd`, `verify_extra_library.gd`, `verify_apk.sh`.
- `docs/` — `clip-speeds.md`, `clip-inventory.md`.
- `.100x/` — the run record: `project.md` (asks), `STATE.md`,
  `decisions.tsv`, `animation-checklist.md` (every animation research
  item mapped to the piece it feeds).

## Known gaps (do not claim fixed)

- No rifle ADS/reload/grenade/knife clips on the rig (pistol only);
  weapon actions are procedural (viewmodel kick, muzzle flash, HUD)
  until the weapon-clips BoneMap retarget lands.
- Dummies on the east wall are visual targets (no damage handler yet);
  the bots are the shootable targets.
- IAP (GodotGooglePlayBilling) is deferred — it forces the Gradle-build
  export path, decided before wiring billing.
- Install-and-open proof is Patrick's phone test + the headless run +
  APK structural verification (no emulator in the sandbox).
- GitHub repo `naturalytic1-design/try-hards-godot` is not created yet:
  no GitHub auth in the sandbox (see decisions.tsv) — the parent
  arranges the push, then the Codespace build runs there.

## Rules

- Godot only. No Unity, no CODM code/art/animation copied (clean-room
  study only). Free only. No sound while testing.
- Every number in the game comes from the Unity v4 reference, the
  movement spec, or a measured clip — never invented.
