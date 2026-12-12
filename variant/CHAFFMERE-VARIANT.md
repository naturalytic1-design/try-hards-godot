# Try Hards Chafmere variant — licence audit + structure

Patrick order 2026-12-12: chafmere/Godot4-FPS-Template code/systems
replace our player/weapon/movement code; our assets + DJMaesen
hands stay inside it. Branch `chafmere-base`. Distinct app id
`com.tryhards.chafmere`, label "Try Hards Chafmere", so it installs
beside the main Try Hards build. Renderer `gl_compatibility`.

## Licence audit (file by file, template HEAD 7130929)

- `LICENSE` — MIT, Copyright (c) 2023 Chaff Games. Code may be
  used/modified/sold with the copyright + permission notice kept.
  Copied to `Player_Controller/LICENSE-CHAFFMERE-MIT.txt`.
- `Player_Controller/scripts/**` (player_character, HUD, Weapon
  State Machine, WeaponSlot, weapon_resource, Projectile +
  melee/rocket/shotgun projectiles, spray_profile, Weapon_Pick_Up,
  reload_clip, bullet, hit_debug) — template code, MIT. SHIPPED,
  with two renames to avoid class collisions with our code:
  `WeaponResource` -> `ChafmereWeaponResource`; hit_debug now
  extends MeshInstance3D (our emissive sphere marker).
- `Player_Controller/Spawnable_Objects/Projectiles_To_Load/
  basic_hitscan_projectile.tscn`, `SprayProfiles/spray_profile_1.tscn`
  — template scenes (no third-party models). SHIPPED.
- `Player_Controller/Weapon_Models/*.glb` (blasterA/D/L/N,
  foamBulletA), `Spawnable_Objects/Weapons/blaster*.tscn`,
  `Clips/blaster_*_clip.tscn`, `Weapon_Resources/blaster*.tres`,
  `player_character.tscn` (embeds Kenney blaster meshes),
  `weapon_animation.res` (blaster animations),
  `HUD ASSETS/crosshair*.png`, `debug_sprite.png`,
  `weapon_resource_icon.svg`, `Example World/**` (Kenney models,
  boxes, targets), `Title.png`, `media/**` — Kenney Blaster Kit /
  example assets; asset licence NOT stated in the template files
  (README only links kenney.nl). NOT SHIPPED — replaced by our
  CAR-15 + DJMaesen hands, our neon map, our crosshair label,
  our hit marker, our target dummies.
- Our assets shipped: CAR-15 `assets/weapons/car15-fpv.glb`
  (hungdo, CC-BY-4.0), DJMaesen arms
  `assets/viewmodel/first-person-arms.glb` (CC-BY-4.0) +
  `resources/fpv_hand_poses.json`, neon map
  `assets/maps/fps_map_pvp_pve_game_neon.glb` (neosearch,
  CC-BY 4.0), our audio (`audio/shot.ogg`, `audio/reload.ogg`),
  our touch icons (`assets/ui/icons/*.svg`). Full credits in
  CREDITS.md / SOURCES.md.

## What replaced what

- Player controller / movement / crouch / lean / sprint: chafmere
  `player_character.gd` (built into a code-assembled player in
  `variant/chafmere_main.gd` because their player scene embeds
  Kenney meshes; AnimationTree crouch/lean blends are original
  animations wired to chafmere's parameter names).
- Weapon system: chafmere Weapon State Machine + WeaponSlot +
  ChafmereWeaponResource + hitscan Projectile + spray profile.
  One weapon: our CAR-15 (30-round, auto, reload 2.3 s). Weapon
  animations are original rig-root motions; the hands rig plays
  its Phase 4 clips (draw/shot/reload/walk/run/idle) in sync.
- Hands: TryHardsFpvBsRig (DJMaesen arms, two-bone IK to measured
  CAR-15 hardpoints, Blender pose data) under chafmere's
  Weapons_Manager, at our HIP/ADS poses. ADS is our touch button
  moving the rig to ADS pose + camera FOV 50.
- Map: our neon arena (ArenaNeon) instead of Example World.
- Touch: `variant/touch_controls.gd`, ported from our TouchUI
  layout/icons — follow-thumb joystick, look drag, FIRE/JUMP/ADS/
  CROUCH/RLD/SWAP buttons feeding chafmere Input actions +
  camera_look(). Keyboard/mouse also work (chafmere actions
  created at runtime).
- Bots/match loop: chafmere has none and none are ported in this
  build. Shootable practice TargetDummy targets only (named
  plainly, not bots). No menu, no score, no battle royale.
- Our old game code (scripts/, main.tscn, test/) remains in the
  repo on this branch but is NOT the running game — main scene is
  `variant/chafmere_main.tscn`. It stays for the touch/bots port
  and so the branch can be compared with smg-hands; deleting it
  is a separate cleanup once Patrick approves this build.
  Exceptions still running from our code: TryHardsFpvBsRig +
  TryHardsViewmodel.load_glb_scene (hands), ArenaNeon (map),
  AudioManager/ItemDB autoloads (project-level, unused by variant).

## 2026-12-12 fix + complete pass (LAN / training / rendering)

- Map rendering: environment now matches the main game (procedural
  sky + sky ambient 0.7, ArenaNeon's single warm sun). The previous
  dark-blue background + blue ambient + second sun rendered the
  glossy neon-blue map as flat solid blue.
- Hip/ADS: measured Phase 4 poses (hip 0.09/-0.12/-0.44 rot
  0.40/0.16/0.14; ADS 0/-0.175/-0.40 so the optic axis at rig
  y=0.175 sits on the camera axis). Pose node and weapon-clip anim
  node are separate, so shoot/reload clips cannot drag the gun out
  of ADS. Spawns are ArenaNeon spawns facing centre, fall-reset to
  a neon spawn (3c10be1 spawn fix); viewmodel shader sign fix from
  3c10be1 applied (abs(f_world) + hint_default_white) even though
  this variant does not apply the shader to the rig.
- Menu (variant/menu.gd, built once, never rebuilt on resize so
  typing is never interrupted): TRAINING / HOST LAN / JOIN LAN.
  Join panel: discovered hosts (tap), room code, direct IP.
- LAN (variant/net_lan.gd): ENet UDP 7777, discovery broadcast UDP
  7778 magic TRYHARDS, room code = host IPv4 base32-encoded (works
  even if broadcast is blocked). Host-authoritative health/death/
  respawn, 15 Hz position/yaw/pitch sync, remote avatars
  (variant/remote_player.gd, group Target so chafmere hitscan
  damages them), shot tracers + positional audio, kill feed, HP HUD.
- Training: 6 patrol dummies that strafe, flash/stagger on hit,
  fall on death, respawn in 3 s; score HUD.
- Chafmere core files (Player_Controller/**) are UNMODIFIED in this
  pass; all new code is integration in variant/ + the shader fix.
  Changed-vs-upstream list: see the commit message / report.
