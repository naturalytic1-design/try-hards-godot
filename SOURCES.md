# SOURCES.md — Try Hards asset + research sources

## Art / models

### Gun meshes — sourced (2026-12-09, Patrick's own downloads)

- **SMG FPS Animations (SET ASIDE 2026-12-11 — Patrick rejected its FPV).** Author **Cransh**, licence **CC-BY-4.0**, source https://sketchfab.com/3d-models/smg-fps-animations-ca37ea9148dc4fcc9cc632175d311b23. File: `assets/viewmodel/smg-fps-animations.glb` (19,062,516 B; source `smg_fps_animations_0_ryvd.glb`). One armature, 83 bones, 8 actions (Idle 40f, Draw 16f, Inspect 175f, Reload fast 95f, Reload full 106f, Run 12f, Shot 8f, Walk 18f). Arms mesh 14,852 tris; own gun meshes 14,430 tris. Integrated direct 2026-12-10, replaced 2026-12-11 by the BS-architecture FPV rig (DJMaesen arms + hungdo CAR-15 part rigs, scripts/fpv_bs_rig.gd). Full credit + licence in `CREDITS.md`.
- **Colt 1911 (ACTIVE 1911 viewmodel, 2026-12-12).** Author **Hung Do (hungdo)** (https://sketchfab.com/hungdo), licence **CC-BY-4.0**, source https://sketchfab.com/3d-models/colt-1911-e9c4fa703b6f4b388d84068c417da642 (both embedded in the GLB extras; corrected 2026-12-12). File: `assets/weapons/colt-1911.glb` (4,858,700 B after spec-gloss -> metallic-roughness material conversion for Godot; source `colt_1911.glb` 4,858,928 B). Static mesh only, 12,266 tris, no armature/actions.
- **Madson D9 (ACTIVE Glock viewmodel, 2026-12-12; second copy hidden at build).** Author **DJMaesen** (https://sketchfab.com/bumstrum), licence **CC-BY-4.0**, source https://sketchfab.com/3d-models/madson-d9-9fb9416c995949d68115ba7298a668ee (embedded in the GLB extras; corrected 2026-12-12 — not hungdo). File: `assets/weapons/madson-d9.glb` (4,101,468 B; source `madson_d9.glb`). Static meshes only, one copy 2,768 tris (base, mag, slide, trigger, bullet, shell); the file contains a second identical copy, use one.
- **Delta CAR-15 (ACTIVE MP5 viewmodel since 2026-12-12; FPV rebuild 2026-12-11).** Author **Hung Do (hungdo)**, licence **CC-BY-4.0**, source https://sketchfab.com/3d-models/delta-car-15-10eed9cddc1e49c490e5c0b55426af3f (embedded in the GLB extras; corrected 2026-12-12). File: `assets/weapons/delta-car-15.glb` (14,943,888 B; source `delta_car-15_2_4wfd.glb`). Static mesh only, 72,754 tris source; Blender-decimated to 21,818 tris, part-split (mag/trigger/charge/receiver), meter scale, grip origin: `assets/weapons/car15-fpv.glb`. Over the 8k budget — flagged.
- **Masterpiece Arms 30 SST SMG (detailed SMG gun mesh — NOT in the game).** "Masterpiece Arms 30 SST SMG" (https://skfb.ly/6TzPJ) by **eNse7en**, licence **CC-BY-4.0**. File: `assets/weapons/masterpiece-sst30-smg.glb` (24,143,984 B; source `masterpiece_arms_30_sst_smg_3_w8qq.glb`); olive-only re-export `assets/weapons/sst30-smg.glb` (8,786,060 B, Khronos glTF Blender I/O v4.2.57). Static gun meshes only, 39,309 tris for all three finishes, one variant ~13,000 tris. Patrick chose **olive** 2026-12-09; do NOT decimate the SST30 (the 8,000-tri budget does not apply). Parked after the 2026-12-10 reversal — the SMG rig's own gun is the viewmodel gun now. Full credit in `CREDITS.md`.
- **First Person Arms rig (DJMaesen, CC-BY-4.0)** — ACTIVE viewmodel arms since the 2026-12-11 FPV rebuild (revival flagged in CREDITS.md). Source https://sketchfab.com/3d-models/first-person-arms-e3c42c05b22944e5839deb8e003f0987, file `first_person_arms.glb` (3,958,804 B). Was the hands base 2026-12-09, set aside 2026-12-10, revived 2026-12-11 for the BS-architecture rig. In repo at `assets/viewmodel/first-person-arms.glb`. See `CREDITS.md` for the author-discrepancy flag (Patrick said Cransh; the file says DJMaesen — credit DJMaesen).
- **NOT used:** `fps_ak_animated.glb` (AK) — Patrick called it rubbish, it stays out of the repo.

- **First-person gun (viewmodel, AK): the real 3dassets.dev Mega Weapon
  Pack model (CC0).** `assets/weapons/mega-ak-wood-stock-rifle.glb`
  (44,564 tris, PBR, no image textures, named pivots charge / magazine),
  integrated 2026-12-08 by Stream A (100x fpv-feel) — see
  `scripts/viewmodel.gd` MEGA_AK_* constants. Source file:
  `references/gun-assets/3dassets-mega-wood-stock-rifle/model.glb`
  (3dassets.dev Mega Weapon Pack, CC0). The original GLB is
  KHR_mesh_quantization, which Godot's GLTFDocument refuses, so the
  integrated file is a Blender 5.3 re-export (plain float accessors);
  the original stays in `references/gun-assets/` as the source. The
  hands (Cinevva viewmodel arms, Blender-cleaned in
  `out/fpv-blender/ak-arms-cooper.blend`, Cooper unified rig) grip this
  gun: right hand on its pistol grip, left hand on its foregrip.
  The other Mega models (service pistol, classic SMG, pump shotgun,
  wood sniper — same pack, same folder) are NOT integrated yet; the
  MP5 / Glock viewmodel guns stay procedural until their Mega models
  prove out after the AK. The 6-gun FPS Guns pack in the same folder
  is the FALLBACK ONLY (toy-like); do not silently swap to it.
  MOBILE BUDGET: the Mega AK is 44,564 tris, over the ~20k target for
  the 2019 phone. The MP4 / emulator capture uses the full-detail
  model; Blender decimation is the fallback if the S9+ struggles —
  not decimated in this run, and the decimation decision is recorded
  in the Stream A report.
- **First-person gun (viewmodel, MP5 / Glock): procedural, no external
  art.** `scripts/viewmodel.gd` builds the MP5 / Glock from tapered
  prisms and cylinders in code (under `_procedural_root`). No model
  file, texture, or copied mesh is used.
- **First-person arms (viewmodel, BUILD 11 Stream D): OUR OWN 72-joint
  Cinevva rig.** `scripts/viewmodel_arms.gd` instances
  `assets/characters/character-cinevva-wz-adjusted.glb` (the game rig,
  CC0 — Cinevva / Quaternius, see the rig row below) and poses its arms
  with the weapon clips the game already ships (`weapon_library.tres`:
  ads_idle / reload / knife_swing / weapon_swap; the rig's own Pistol
  Aim Neutral / Pistol Reload for the Glock). No code, model or animation
  from any other FPS-hands repo is used; only generic FPS technique
  (frozen aim pose, one-shot clips, measured hand offset). NOTE (rig
  switch, 2026-12-06): the main rig is moving to the UAL 65-joint
  skeleton — the arms are still Cinevva until the Lead decides; see the
  Stream D report for the rework scope.
- **No Kenney / Quaternius gun model is used.** Evaluated for BUILD 9
  (Gun stream): a free licensed pack would still need per-weapon
  proportion work (AK vs MP5 vs Glock) and an import that must survive
  the Compatibility (OpenGL ES) renderer on Android, while the
  procedural gun already matches the three weapons' proportions and
  costs nothing to load. If a future pass wants a sourced model, record
  its exact URL + licence here first.
- **HUD action-button icons (BUILD 13 Stream I): custom-drawn, no
  external source.** `assets/ui/icons/` — fire.svg (crosshair),
  jump.svg (person jumping), slide.svg (person sliding), ads.svg
  (scope reticle), crouch.svg (person crouching), knife.svg (knife),
  reload.svg (magazine + circular arrow), swap.svg (opposed arrows),
  nades.svg (grenade). White silhouettes on transparency, 128x128,
  drawn from scratch for this build in `scripts/touch_ui.gd`
  (BUTTON_ICONS); no ripped game art, no icon set, no copyrighted
  image. A CC0 set (e.g. Kenney) was considered and not needed — the
  figures are custom. The pause "II" button and the edit-mode DONE
  button keep text labels. The NADES grenade count ("x1"/"x0") moved
  from button text to a small badge label on the button, because an
  icon button cannot also carry readable text.

## Code / numbers research (licences as noted in `scripts/viewmodel.gd`)

- COBRA FPS Feelkit — `Feel_Arcade.tres` numbers (MIT).
- Jeh3no `Godot-simple-FPS-weapon-system` — WeaponResource layout (MIT).
- BoomerShooter `Player.gd` — sprint/ADS FOV shape.
- gdquest-demos `godot-4-FPS-arms` — SubViewport viewmodel structure,
  sway-from-angular-velocity pattern (code MIT; art CC-BY-NC-SA 4.0 —
  **art never copied**).
- Bukkbeek `GodotFPS-Template` `weapon.gd` — ADS FOV 60, hip/ADS positions.
- **Call of Duty Movement in Godot 4 — TheHyper-Dev
  (https://github.com/TheHyper-Dev/Call-of-Duty-Movement-in-Godot-4),
  MIT Licence (Copyright (c) 2024 TheHyper-Dev).** Reference copy at
  `references/cod-movement-godot4/`. BUILD 11 (Stream A) adapts its
  IDEAS to GDScript — Quake-style ground friction (speed-dependent
  drop), accelerate with an addspeed clamp, air accel as a fraction
  of ground accel, sprint/tac-sprint accel multipliers, camera tilt
  on sprint/tac sprint, and the 3 s tac-sprint stamina pool with a
  HUD bar. No C# was copied into the project; the movement, camera
  and HUD code is our own GDScript written from the reference's
  design. Speeds were NOT taken from the reference — walk 4.8 /
  sprint 5.5 / tac 7.0 m/s are our own Warzone-retuned spec.

## Map stream (PvP arena, 2026-12-05)

- **PvP arena (`scripts/arena_pvp.gd`): procedural, no external art.**
  All geometry, materials and the concrete ground texture are generated
  in code (seeded, deterministic). No model file, texture, or copied
  mesh is used. No licence needed.
- **Neon map — the PLAYED map from 2026-12-09 (replaces ArenaPvP;
  the old procedural arena stays in the repo as fallback/reference
  only, it is no longer loaded).** "FPS MAP PVP, PVE GAME NEON"
  (https://skfb.ly/pAKqt) by neosearch, CC-BY 4.0
  (http://creativecommons.org/licenses/by/4.0/). File:
  `assets/maps/fps_map_pvp_pve_game_neon.glb` (1,263,132 B, 50
  meshes, 22,322 tris). Licence confirmed by Patrick 2026-12-09 —
  cleared for use with attribution. Static only, no armature, no
  actions. Ground slab 46 x 22 m, 14 big cover blocks + 10 small neon
  cubes, 2 materials (glossy neon blue; red emissive strips, strength
  10). No image textures. Wired by `scripts/arena_neon.gd`
  (runtime GLTFDocument load, box collision from measured AABBs,
  8 spawns, navmesh bake).

## Character rig + animation clips (Anim stream, 2026-12-05)

Clean-room rule: no CODM / LWRP / Warzone art or code. Warzone was
studied from observed gameplay frames only, never ripped game files.

**`assets/characters/character-cinevva-wz-adjusted.glb`** — the game rig:
66-joint Mixamo soldier (72 joints with twist + weapon bones), 44 clips.

- Mesh source: Patrick's own file `rigged-model_0_730c.glb` (16.5 MB,
  44 clips) — a Mixamo soldier character. Mixamo characters are free
  for commercial use in a shipped game (Adobe Mixamo FAQ: free with an
  Adobe ID, no attribution, commercial use allowed) and must NOT be
  redistributed as raw asset files — so this GLB ships only inside the
  game build, never as a standalone asset.
- Clip source: the **Cinevva Animation Library** —
  https://app.cinevva.com/tools/animations — "Free Character Animation
  Library: 260 CC0 Motions and 99 Poses". Licence: **CC0 (public
  domain)** — free for commercial use, including modification and
  redistribution, no attribution required. The clips come from the
  **Quaternius Universal Animation Library**. Collected 2026-11-27
  (see `~/workspace/rust-game/assets/cinevva/README.md`).
- Warzone adjustment: `~/workspace/rust-game/assets/cinevva/WZ_ADJUSTMENT_REPORT.md`
  (2026-11-27) — Sprint lean reduced 34° → 21°, slide right-hand fixed
  to trail on the ground, retargeted onto the soldier rig. The report's
  frame-by-frame sprint pick is why Cinevva Sprint (not Mixamo RunFast)
  is the sprint clip.

**Why no replacement was sourced:** the owner's "meh animations"
complaint traced to the BlendSpace blend points / step rates, not the
mesh — walk played a sprint clip at 1.76x speed, crouch played an
upright sprint at 3x. Those are fixed in code
(`scripts/character_animation.gd`). No free candidate clearly beats
this rig: it is already Warzone-adjusted, and all 83 clips are keyed to
its skeleton. The known CC0 alternatives (KayKit Adventurers,
Quaternius Ultimate Animated Character Pack, Polygonal Mind 100 Avatars
— see https://app.cinevva.com/guides/free-rigged-3d-character-models)
use different skeletons/styles and would need all 83 clips re-targeted
for no proven gain. A different Mixamo character would share the
`mixamorig_*` bone names, so a swap stays feasible later if Patrick
wants a new look — it is a mesh swap, not a re-animation.

| Source file | Clips | Licence | Notes |
|---|---|---|---|
| `character-cinevva-wz-adjusted.glb` | 44 | CC0 (Cinevva / Quaternius, see above) | Locomotion, slide, crouch, jump, pistol aim/reload, Dead |
| `character-mixamo-full16.glb` | 16 | Mixamo — free commercial use in games, no redistribution of raw files | Strafe L/R, dodges, mantle, run/sprint/walk/crouch-walk/jump/slide/death variants |
| `character-dive.glb` | 1 | Mixamo (same) | Dive |
| `character-mantle.glb`, `character-mantle-med.glb` | 1 + 1 | Mixamo (same) | Mantle variants |
| `character-transitions.glb` | 9 | Mixamo (same) | 0.29 s transitions (walk_to_sprint, sprint_to_slide, …) |
| `character-ads-diagonals.glb` | 2 | Mixamo (same) | ADS walk diagonals |
| `character-weapon-clips.glb` | 9 | Mixamo (same) — **NOT yet usable** | Blender `.L/.R` skeleton; needs a BoneMap retarget before joining the library (open stretch, see `docs/weapon-retarget-report.md`) |

Merged library: `assets/characters/extra_library.tres` (74 clips) +
`assets/characters/weapon_library.tres` (retargeted weapon clips),
built by `tools/merge_animations.gd`. Full inventory:
`docs/clip-inventory.md`. Measured ground speeds:
`docs/clip-speeds.md` (`tools/measure_clip_speeds.py`).

Clip picks that matter (measured with `tools/probe_anim_clips.gd`,
Dec 2026, not guessed):

- Locomotion BlendSpace: Idle 0 → Walking 1.20 → Running 2.34 →
  Sprint 2.72 → RunFast 3.86 → extra/sprint 4.83 (all measured natives).
- Crouch branch: Crouch Idle 0 → Crouch Forward 0.50 (deep crouch,
  hips 0.55 m vs 0.97 standing). `extra/crouch_walk` (1.19) was
  rejected — it is a shallow sneak (hips 0.75–0.85 m), not readable as
  crouching at 15 m.
- Jump: `extra/jump` (hips 0.54 → 1.56 m). Cinevva "Jump" has frozen
  hips (0.97 m throughout) — fallback only.
- Slide: Cinevva "Slide" (hips 0.15–0.18 m, true low hold).
  `extra/slide` stands back up — not used.
- Death: Cinevva "Dead", first 1.25 s trimmed (stand/rise preamble);
  ends prone (hips 0.33 m) and holds.

## Audio (Sound stream, 2026-12-05, BUILD 8)

All sounds are Mixkit sound effects under the **Mixkit Sound Effects Free
License** (https://mixkit.co/license/ — "Sound Effects Free License"):
free for commercial and non-commercial projects, **including video
games**, no attribution required. Two hard limits: the sounds may NOT be
redistributed on their own (as stock, in a tool/template, or with source
files) — shipping them inside the game build is the permitted use — and
they may NOT be registered with any rights-management service (e.g.
YouTube Content ID). Verified 2026-12-05 from Mixkit's own licence page
and FAQ ("Can I use Sound effects in commercial projects? Yes… for
example you can download and use sound effects in projects you create
for YouTube, Social Media and Online Marketing ads"; "Do I need to
credit Mixkit…? Attribution is appreciated but not required").

Source files were the items' own preview downloads from
`https://assets.mixkit.co/active_storage/sfx/<id>/<id>-preview.mp3`.
Converted with ffmpeg only (trim + fade, mono, 22050 Hz, OGG Vorbis);
no pitch/EQ/mixing baked in. No CODM / LWRP / Warzone audio is used.

| File (`audio/`) | Mixkit item | ID | Licence |
|---|---|---|---|
| `shot.ogg` | "Game gun shot" | 1662 | Mixkit SFX Free License |
| `footstep_a.ogg` | "Grass step" | 1920 | Mixkit SFX Free License |
| `footstep_b.ogg` | "Heavy grass step" | 1922 | Mixkit SFX Free License |
| `reload.ogg` | "Shotgun pump" | 1659 | Mixkit SFX Free License |
| `hit.ogg` | "Video game retro click" | 237 | Mixkit SFX Free License |
| `ui_click.ogg` | "Select click" | 1109 | Mixkit SFX Free License |
| `match_start.ogg` | "Warfare horn" | 2289 | Mixkit SFX Free License |
| `match_end.ogg` | "Huge crowd cheering victory" | 462 | Mixkit SFX Free License |
| `ambient.ogg` | "Tactical drone ambience" | 2744 | Mixkit SFX Free License |

### Per-gun / per-action sounds (2026-12-17, Patrick: sound/hit/body feel)

Gunshots are REAL firearm recordings, one specific sound per gun, from
**The Free Firearm Sound Library** by Ben Jaszczak, Brian Nelson, Kevin
Heras and Matthew Nanney (Still North Media), **CC0 1.0** (no rights
reserved, commercial use, credit given here anyway):
https://opengameart.org/content/the-free-firearm-sound-library
Prepared SFX takes excerpted (single shot, mono, loudness-normalised,
tail fade; `_far` = same take low-passed for distant/world playback):
`fire_ak47.ogg` = AK-47 C_29P; `fire_colt1911.ogg` = 1911 A_42P;
`fire_glock.ogg` = Walther PPQ X_31P (9mm striker pistol, Glock-class —
no Glock recording exists in the library, not represented as one);
`fire_mp5.ogg` = Carl Gustav M45 G_24P (9mm SMG, MP5-class, one round
cut from a burst — not represented as an MP5 recording).

Foley/UI/feedback from **Kenney** (kenney.nl) **Impact Sounds** +
**Interface Sounds**, **CC0 1.0**, credit given anyway:
surface footsteps (`step_concrete/grass/wood/carpet_a|b` =
footstep_<surface>_000/002), `slide` (footstep_snow_000 pitched down),
`land_soft/hard`, `dive_land` (impactSoft), `mantle`
(footstep_carpet_003), `hit_body/head` (impactPunch), `damage_taken`
(impactPunch_heavy low-passed), `casing` (impactTin), `dry_fire`
(interface click_001), `kill_confirm`/`ui_confirm` (confirmation),
`ui_select` (select_001), `ui_back` (back_001). Per-gun reloads
(`reload_ak47/mp5/glock/colt1911`) are sequences layered from Kenney
impactMetal/impactTin/interface click/close/toggle at gun-specific
mag-out/mag-in/rack timings. All converted mono 44.1 kHz OGG Vorbis.

Manager: `scripts/audio_manager.gd` (`TryHardsAudioManager`, autoload
name `AudioManager`). Per-file notes + integration call sites:
`audio/README.md`. Tests: `test/test_audio.gd`.

## Gunsmith / loadouts (gap #4, 2026-12-05)

Clean-room rule, same as the rest of the repo: no CODM / Blood Strike
code or art. The CODM playbook (`~/workspace/custom-skills/codm-mobile-fps-playbook/SKILL.md`
§5 and §12, and `~/workspace/research_notes/codm-how-it-is-built-20261129-0834/report.md`)
is the MODEL for the SHAPE of the system only — data-driven per-weapon
tuning (damage bands, range bands, head/limb multipliers, fire rate,
ADS time, sprint-to-fire, hip/ADS spread, recoil, bullet velocity)
and attachments that trade spread / recoil / range / ADS time in
percent terms. **No CODM number was copied**: CODM's exact attachment
values, damage tables and perk values were never a source here.

- **Stock weapon numbers** (`scripts/weapon_tuning.gd`,
  `resources/tuning/*.tres`): from our own `scripts/weapon_defs.gd`
  (the Unity port) and `resources/weapons/*.tres` — same values the
  game already ships. Damage bands are `WeaponDefs.damage_at()` at
  0 m / 25 m / 45 m, computed, not copied from anywhere.
- **ADS time, sprint-to-fire, bullet velocity, limb multiplier**:
  our own tuning choices for this game (rifle slow/steady, SMG fast,
  pistol fastest to aim), recorded in `WeaponTuning._EXTRA`.
  Bullet velocities (650 / 420 / 360 m/s) are gameplay tuning, NOT
  real-world firearm data and NOT CODM's published 900–950 m/s
  examples.
- **Attachment numbers** (`scripts/attachment_defs.gd`): our own
  tuning, chosen per slot (e.g. long barrel −10% vertical recoil,
  −15% horizontal, +10% range, +10% ADS time). Composition rule:
  modifiers multiply (two −10% recoil attachments give 0.81×, never
  0.80×) and the total per-stat multiplier is clamped to the CAPS
  table in the same file.
- **Perk numbers** (`scripts/perk_defs.gd`): our own tuning
  (e.g. Toughness 40% less flinch, Sleight of Hand 15% faster
  reload). Same compose rule as attachments; non-stat effects
  (flinch, ammo on kill) are carried as data flags for the plug-in
  step.
- **Loadout + persistence** (`scripts/loadout.gd`,
  `scripts/loadout_store.gd`): own code, same ConfigFile-in-`user://`
  pattern as `scripts/settings.gd`. No external source.
- **Loadout screen** (`scripts/loadout_ui.gd`): own code, built in
  code with `TryHardsUiKit` like the settings panel. No external art.

## Art stream — sourced models (2026-12-05)

All models CC0, downloaded as single GLBs (no account), imported clean
in Godot 4.7.2 with zero import errors, and rendered to
`out/art-<name>.png` by `tools/probe_art_assets.gd`. Placement, scale
and orientation for each model: `assets/ART_NOTES.md`. Tests:
`test/test_art_assets.gd` (existence + load + tri budgets).
Total added weight: ~252 KB of models + ~40 KB of atlases.

| Model | File | Source | Licence | Tris | Used by |
|---|---|---|---|---|---|
| Rifle (Quaternius, zombie-apocalypse-kit) | `assets/weapons/rifle-quaternius-zombie.glb` (+ extracted `rifle-quaternius-zombie_0.png` atlas) | https://app.cinevva.com/game-assets/free-3d-weapon-models (original: Quaternius, https://quaternius.itch.io/50-lowpoly-guns) | CC0 | 2,103 | Gun stream — AK viewmodel replacement (scale 0.5, muzzle +Z, rotate Y PI) |
| Pistol (Kenney, weapon-pack) | `assets/weapons/pistol-kenney.glb` | https://app.cinevva.com/game-assets/free-3d-weapon-models (original: Kenney, https://kenney.nl/assets — weapon-pack) | CC0 | 350 | Gun stream — optional Glock replacement (scale 0.68) |
| Crate-strong (Kenney, Platformer Kit) | `assets/props/kenney-platformer-kit/crate-strong.glb` + `Textures/colormap.png` | https://kenney.nl/assets/platformer-kit | CC0 | 428 | Map stream — crate cover (scale 2.0 -> 1.2 m) |
| Barrel (Kenney, Survival Kit) | `assets/props/kenney-survival-kit/barrel.glb` + `Textures/colormap.png` | https://kenney.nl/assets/survival-kit | CC0 | 412 | Map stream — barrel cover (scale 4.2/3.05/4.2 -> 1.0 m x 1.05 m) |
| Construction barrier (Kenney, City Kit Roads) | `assets/props/kenney-city-kit-roads/construction-barrier.glb` + `Textures/colormap.png` | https://kenney.nl/assets/city-kit-roads | CC0 | 60 | Map stream — low barrier cover (scale 5.7/10.1/10.7 -> 0.6 x 1.2 x 2.4 m) |
| Tower complete small (Kenney, Pirate Kit) | `assets/props/kenney-pirate-kit/tower-complete-small.glb` + `Textures/colormap.png` | https://kenney.nl/assets/pirate-kit | CC0 | 650 | Map stream — structure piece / landmark (scale 1.0, 6.8 m tall) |

Licence verification (read on the page before downloading, 2026-12-05):
- Cinevva weapon-models page: "Every model here is CC0 … No account,
  no signup, no attribution required." Lists "Rifle Quaternius CC0"
  and "Pistol Kenney CC0".
- Quaternius "50+ LowPoly Guns" (itch.io): "Free for everyone to use
  in any project, even comercially! (CC0)". Caveat: Quaternius
  published a Quaternius Asset License (QAL v1.0, 2026-08-28) that
  governs *future* releases; earlier packs are not changed
  retroactively and the zombie-apocalypse-kit / guns pack pages still
  show CC0.
- Kenney pack pages (pirate-kit and platformer-kit opened):
  each shows "CC0 License" on the page. Kenney is uniformly CC0
  across kenney.nl.
- Kenney GLBs reference their pack atlas by relative URI
  (`Textures/colormap.png`) — the atlas is shipped beside each GLB
  and is part of the same CC0 pack.

Evaluated and NOT used (do not re-source without a new reason):
- Kenney shotgun (`weapon-pack/shotgun.glb`, 663 tris) — no shotgun
  weapon exists in the game; big slab receiver, not clearly better
  than the procedural gun.
- Kenney space-kit rifle (106 tris) — sci-fi blaster look, does not
  fit a realistic FPS.
- Kenney pirate-kit `tower-watch` (248 tris) — the top cabin of a
  watchtower only, no legs; unusable alone.
- Kenney factory-kit `structure-high` (268 tris) — a pipe frame, too
  weak to read as a structure piece.
- Character variation — NONE sourced, deliberate. No free character
  clearly works with the 72-joint Mixamo rig: KayKit Adventurers and
  the Quaternius Ultimate Animated Character Pack use different
  skeletons and would need all 83 clips re-targeted. The only clean
  swap is a different Mixamo character (same `mixamorig_*` bones),
  which needs a Mixamo download behind an Adobe ID login — not
  available to this stream. See `assets/ART_NOTES.md`.

## Video mocap + reference (VideoMocap stream, BUILD 10, 2026-12-06)

**Route decision (step zero, verified 2026-12-06): Plask Motion FREE is
NON-COMMERCIAL — do NOT ship Plask-free mocap in the game.** Read
directly from Plask's own Terms of Service
(https://plask.ai/en-US/docs/100002, last updated 2023-04-05):
"You may only utilize the Service for personal non-commercial use."
The commercial licence goes only to "Paid Users who subscribe to the
Commercial subscription plan" — a plan name the pricing page
(https://dev.homepage.plask.ai/en-US/pricing) does not list at all
(Freemium / Standard $18-mo / Pro $50-mo only). Plask's FAQ says
animations you create belong to you, but the ToS default is personal
non-commercial. Plask's free tier is 15 s/day, FBX/GLB/BVH export,
full-body + hand — but the licence kills it for a shipped game.
Plask's public API (https://pose-api.plask.ai, docs
https://plask.ai/en-US/docs/8) exists but needs a paid account + API
key + paid credits — no free route an agent can run, and no sign-ups
on the owner's behalf. **Route switches to Rokoko Vision
(Rokoko Create, free Starter): 30 s/month Vision AI video-to-motion,
FBX export with a Mixamo skeleton preset, and Rokoko Create's FAQ
states "all generated data with text-to-motion and with video-to-motion
can be used commercially"** (verified via Rokoko's own FAQ as quoted
by Asset Forge Index 2026-10-19 and StarterLoot 2026-10-31; Rokoko
Services Terms 3.1/6.3: you retain all rights to your User Content).
Backup: Autodesk Flow Studio free (300 credits/month, FBX export,
Autodesk's terms allow commercial use on all tiers including Free;
free rendered video is watermarked 720p, the FBX mocap data is not
the video). DeepMotion free is also NON-COMMERCIAL (personal use
only) — never use it for this game. Full tool table + exact Rokoko
browser steps: `out/video-mocap-test.md`.

**Video source order (Patrick, 2026-12-06): YouTube ONLY. DVIDS was
checked first (1031513 marksmanship — no slide, standing fire only;
954103 battle drill — wide multi-person bounding shots; 957988
obstacle course — downloaded, not vetted) and then DROPPED on
Patrick's order. Pexels/Mixkit also dropped. Everything below is
YouTube.**

**Licence rule for every video below: Standard YouTube Licence
(reference for hand-keyframing ONLY) unless marked Creative Commons.
Licence check method: `yt-dlp --dump-json` returns no licence field
for a Standard-licence video and a CC string for a CC video; all 21
videos checked returned no licence field, and none of the 8 opened
YouTube pages shows a CC notice. NO Creative Commons video was found
for any move in this search — so NONE of these may be an AI mocap
input. If a CC video is found later, it must be re-verified (licence
string in metadata + CC notice on the page) before any upload.**

**Rig verified:** `~/workspace/rust-game/assets/character-cinevva-wz-adjusted.glb`
MD5 `0ae531c7a1cfc009ba74d70189796125` — matches the source of truth.

### FINAL PICKS (one per move — all YouTube, all reference-only)

| Move | Video (FINAL PICK) | Uploader | Dur. | What it shows / vetting |
|---|---|---|---|---|
| **Slide** (priority: one hand on floor, weapon in other) | https://www.youtube.com/watch?v=3obl1jzIomI — "SpeedQB SLIDING 101!!!" | n00b soft (Taiwan SpeedQB) | 7:06 | Dedicated sliding breakdown for speedsoft/SpeedQB. Real players sliding low across indoor courts with rifles, third-person angles. Page opened + full video downloaded + frame-vetted (contact sheets). Tutorial with cuts/talking, NOT a single static take — hand-keyframe reference, not mocap input. Slide demos in gameplay inserts ~2:30–4:10. |
| **Drop-shot / prone** | https://www.youtube.com/watch?v=jwZw43NpT30 — "Dan Brokos - Standing to Prone Carbine Drill" | RECOILtv | 1:56 | Standing → kneel → prone → fire → recover, single shooter, outdoor range, good light, mostly static camera. Page opened + downloaded + frame-vetted. Best drop-shot reference found. |
| **Mantle / climb over wall** | https://www.youtube.com/watch?v=jSADPOMxQHA — "Kong Vault Tutorial" | Parkour Community Teahouse | 1:00 | Kong vault: run, hands on obstacle, legs through, land. Single person, side view dominant, good light. Page opened + downloaded + frame-vetted. Closest parkour vault to a wall mantle. |
| **Tactical sprint** | https://www.youtube.com/watch?v=up8ZN_PLgiU — "Running with a Carbine - Haley Strategic D5 Carbine" | Shofar Defense | 6:40 | Proper way to run with a carbine in high/low port, Haley Strategic D5 course. Page opened, metadata-verified. |
| **Jump / landing** | https://www.youtube.com/watch?v=fRenDRUjtyU — "Basic Landing Tutorial \| Learn Parkour" | StormFreerun | 4:58 | Fundamental jump landing techniques, single demonstrator. Page opened, metadata-verified. |
| **Death / collapse** | https://www.youtube.com/watch?v=rMds59dFM8I — "How to do a STUNT FALL (Judo Side Fall)" | Ruustic (stuntman Rustic Bodomov) | 6:18 | Judo side fall turned into a stunt fall for fight scenes, single person, instructional. Page opened, metadata-verified. |
| **ADS / idle** | https://www.youtube.com/watch?v=WzIrxnj2KF4 — "Master Basic Rifle Positioning: Low Ready" | E3 Firearms Association | 3:45 | Low ready → shoulder → on-target rifle positioning, standing. Page opened, metadata-verified. |
| **Warzone timing ref** | https://www.youtube.com/watch?v=HjlRyvwdmVA — "How To Become a MOVEMENT Demon on Warzone" | Crashers | 3:49 | In-game Warzone movement incl. slide + slide-cancel — for the exact move TIMING only, never for mocap input (Activision game footage). Page opened, metadata-verified. |

### SHORTLIST (backups — metadata-verified via yt-dlp, page NOT opened)

- Slide backup: https://www.youtube.com/watch?v=bN2L4wZoL_4 — "Airsoft Skill Gaps Are Crazy | Speedsoft Tournament Practice", Valiant Airsoft, 8:43. Downloaded + frame-vetted: almost all first-person GoPro, only a few third-person slide glimpses. Weak backup.
- Drop-shot backup: https://www.youtube.com/watch?v=UQyKgBWbTsE — "Dropping to Prone - Training Drills EP.22", The Tactical Rabbi, 3:26.
- Mantle backups: https://www.youtube.com/watch?v=t-WQINn-HRU — "Step Vault - Learn Parkour", 2:31; https://www.youtube.com/watch?v=9E-QcfGC0rQ — "How to DASH VAULT - Parkour Tutorial", 2:46.
- Sprint backup: https://www.youtube.com/watch?v=nalma_MtAaE — "The Tactical Games: GTI 2021 Sprint Bryan Oten", Central VA NAAGA, 2:52.
- Jump backup: https://www.youtube.com/watch?v=EJb-pkmv-7Y — "How To Do Parkour: Landing tutorial", Zoic Nation, 2:49.
- Collapse backup: https://www.youtube.com/watch?v=ZVzzJ4xDgoE — "How to Fall Safely - 3 Breakfall Techniques", GMB Fitness, 4:08.
- ADS backup: https://www.youtube.com/watch?v=fyM72pMzX7k — "Shooting Stance & Grip | Pro's Guide to Rifle Shooting Fundamentals", UF PRO, 7:17.
- Warzone backup: https://www.youtube.com/watch?v=kQPN0N38q64 — "The ULTIMATE Warzone Movement Guide", Zyro, 52:52.

### REJECTED after checking (do not re-pick without a new reason)

- https://www.youtube.com/watch?v=Dj8PcjxlkyQ — "Airsoft - Ball Pit & Slide at Airsoft Game" (Airsoft CamMan, 0:51). Title says "slide" but the video is a PLAYGROUND slide + ball pit at an airsoft venue, not a movement slide. Page opened, description confirms.
- DVIDS 1031513 (public domain, U.S. Army Marksmanship Unit, Fort Bragg) — marksmanship course, standing rifle/pistol fire only, no slide. Dropped with the whole DVIDS route on Patrick's order.
- DVIDS 954103 (battle drill 3 & 7 B-roll) — bounding/drop-to-prone exists but wide multi-person shots, moving camera. Dropped with DVIDS.
- Mixkit 855 "Baseball player slides into base" (Mixkit free licence) — ground-level head-on camera, player runs AT the lens, dirt covers the lens at the end. Reference only, not mocap-usable. Dropped with non-YouTube sources.
- Pexels 6008792 "Man Going Down a Wall" (Mary Taylor, 4K parkour wall jump, Pexels free licence) — page verified, but download blocked by Cloudflare 403 via yt-dlp. Dropped with non-YouTube sources.

### Rules (standing, from the brief — still binding)

- Videos are REFERENCE and (only if CC/free) mocap source for GENERIC human movement. Never copy a copyrighted character, choreography, or distinctive performance. Never lift video or audio into the game.
- The current in-game slide already has BOTH hands trailing on the ground (WZ adjustment: right hand IK-baked to 0.07 m, torso 43.2° recline). What Patrick's slide adds is the asymmetry: ONE hand on the floor + WEAPON held ready in the other. No clip in the game has a rifle in hand — the weapon is parented in-game.
- Local working copies of downloaded reference videos live OUTSIDE the repo at `~/workspace/mocap-src/` (not committed, not game assets). No video or audio from any source is shipped in the game.

## Slide hunt + full move list (SlideHunt stream, BUILD 10, 2026-12-06)

**SOURCE-RULE CORRECTION (Patrick, 2026-12-06): the "YouTube ONLY" order in the
VideoMocap section above is SUPERSEDED. Patrick lifted all source restrictions
("use any useful video from any source", "check instagram if you like", "pick
the best ones"). Instagram and Facebook are approved sources, no login needed.
DVIDS is back for the mantle pick below (Patrick put it on the list himself).**

**Licence rule for this section — read first:** every Instagram / Facebook /
YouTube video below is **Standard licence / platform terms (reference for
hand-keyframing ONLY, never an AI mocap input)** unless marked otherwise.
Licence check method: `yt-dlp --dump-json` returns no licence field for
Standard-licence videos; all YouTube/IG/FB videos checked returned no licence
field, and no page shows a CC notice. **The ONLY AI-mocap-legal clips found in
this hunt are the two PUBLIC DOMAIN ones: DVIDS 955921 (U.S. Army video) and
FC-11 (Wikimedia Commons, public domain).** That means the slide still has NO
legal AI-mocap input — hand-keyframe it from the references. The mantle is
the first move with a legal AI-mocap input (DVIDS, public domain).

**Rig verified:** `~/workspace/rust-game/assets/character-cinevva-wz-adjusted.glb`
MD5 `0ae531c7a1cfc009ba74d70189796125` — matches the source of truth.

### THE SLIDE (priority: one hand on floor, weapon in the other)

| # | Video | Author | Dur. | Licence | What it shows / vetting |
|---|---|---|---|---|---|
| 1 | https://www.facebook.com/reel/2137610943668619/ — "slide cancel is real" (Diablo on Rebirth Island) | Aggo Play (Facebook) | 29.8 s | Standard (FB terms) — reference only | BEST real-person slide material, but as published it is a **reaction video**: streamer picture-in-picture on top half for most of the 30 s, captions overlaid. Underlying Diablo airsoft footage: player sliding on knees through doorways, double-slide dodge, climbing over barriers, replica rifle. Slide moments ≈ 6–8 s (slide through doorway), ≈ 15–17 s (double slide), ≈ 26–28 s (low slide through doorway). Downloaded + frame-vetted (contact sheet `~/workspace/mocap-src/frames-slidehunt/fb-aggo-sheet.png`). Cuts + overlay + small in-frame size = poor mocap input; good vibe/keyframe reference. |
| 2 | https://www.instagram.com/reel/DW7RerDDRqf/ — "Bro is out here slide cancelling irl" | World Clips (@world.clips6) | 14.7 s | Standard (IG terms) — reference only | Real person sliding across a dark indoor floor with a toy blaster, crouching low, aiming around corners. **FIRST-PERSON throughout** — the body is never visible, so the pose cannot be keyframed from it. Page opened + downloaded + frame-vetted (`ig-DW7RerDDRqf-sheet.png`). Proves the move exists; not a pose reference. |
| 3 | https://www.instagram.com/reel/DfcjzDiMBe1/ — Hollow Point Group operator slide | Hollow Point Group (@hollowpointgroup_, verified, 313K followers) | 13.9 s | Standard (IG terms) — reference only | Single operator, full tactical gear, outdoor gravel range. Runs with rifle, drops into a knee-slide, kneels and fires, transitions rifle↔pistol. **First slide ≈ 2.0–3.5 s** (run → drop to knee-slide → kneel fire). Comments praise the slide's fluidity and compare it to COD slide-cancel. Page opened + downloaded + frame-vetted (`ig-hp1-sheet.png`). Rifle held two-handed throughout; no hand on the floor visible — knee-slide, not the exact Warzone pose. |
| 4 | https://www.instagram.com/reel/Dd_0Dm7MsXd/ — Hollow Point Group slide #2 | Hollow Point Group (@hollowpointgroup_, verified) | 12.4 s | Standard (IG terms) — reference only | Single operator, outdoor range, gravel. Running → kneeling → prone behind green barricades with AR-style rifle, live fire. **Slide ≈ 0.5–1.5 s** (run → low slide → kneel). Comments praise the 'slide' as smooth and game-like, referencing COD slide-cancel. Page opened + downloaded + frame-vetted (`ig-hp2-sheet.png`). Rifle two-handed; knee-slide, not the exact Warzone pose. |
| 5 | https://www.youtube.com/watch?v=MUbSk8GJQgg — "The #1 BEST Movement Guide for MW4 Warzone" | Ekota | 21:08 | Standard YouTube — reference only | IN-GAME reference for what the slide must LOOK like: slide-cancel 2:09, slide to prone 3:31, slide to prone through door 14:03, movement combos 16:32. Metadata-verified (yt-dlp). Activision game footage — timing only, never a mocap input. |
| NEW | https://www.instagram.com/reel/DSDVEpSj8C1/ — "Rate the slide cancel" | Chris Caputo (@chriscaputo14) | 9.8 s | Standard (IG terms) — reference only | **SlideHunt find, best clean third-person slide for keyframing.** Single player, outdoor paintball turf, bright sun, slow motion, camera follows. Runs toward camera, drops to one knee, slides across turf with marker held up aiming, rises back to feet. **Slide ≈ 3.5–6.0 s.** Page opened + downloaded + frame-vetted (`ig-caputo-sheet.png`). Marker two-handed (aiming), no hand on floor — knee-slide, not the exact Warzone pose. Slow-mo means timing must be re-timed for the game; do NOT feed slow-mo to AI mocap as-is. |
| NEW | https://www.instagram.com/reel/DSIuNGVEuFi/ — slide elimination | HOSTILE AIRSOFT (@hostileairsoft), co-authors SpeedQB / Valiant Airsoft / Tac City Airsoft | — | Standard (IG terms) — reference only | Indoor paintball arena, player rises from behind an obstacle and slides while holding a marker, aiming at a second player ("sliding into that last elimination"). Page opened + summary-verified; NOT downloaded/frame-vetted. Candidate, not a pick. |
| — | https://www.youtube.com/shorts/IABRXFQQIdw — "SLIDE CANCEL IN REAL LIFE... #Paintball #Airsoft #Shorts" | CJK | 5.3 s | Standard YouTube — reference only | Real player on an outdoor paintball field runs, drops into a low knee-slide with marker shouldered, pops up behind a bunker. **Slide ≈ 3.6–4.4 s.** Page opened + downloaded + frame-vetted (`yt-IABRXFQQIdw-sheet.png`, frames at 4.0/4.4 s). Marker two-handed; knee-slide, not the exact Warzone pose. Near-miss, one line. |
| — | https://www.youtube.com/watch?v=6nGibU2RSGY — "When You Forget to Slide Cancel IRL (Airsoft)" | Captain Buddy | 8 s | Standard YouTube — reference only | Description confirms: "Just a little spill I took during an airsoft game." A fall, not a controlled slide. Metadata-verified. Rejected. |
| — | https://www.facebook.com/reel/908226445269694/ — "HOW TO PLAY COD WARZONE" staircase meme | Cane John | 13.5 s | Standard (FB terms) — reference only | Funny, but a tumble down stairs, not a clean slide. Reference only, not a pick. Metadata-verified. |
| — | https://www.instagram.com/reel/DRtpK80jkt4/ — Diablo reaction | Nolan Haghian (@evaderszn) | — | Standard (IG terms) — reference only | Split-screen reaction to the SAME Diablo on Rebirth Island footage as pick #1. No new move footage. Not a pick. |
| — | https://www.instagram.com/reel/DPhWJxOiP5T/ — DDG slide-cancel fail | StreamCreamTv (@streamcreamtv) | — | Standard (IG terms) — reference only | Streamer attempts a real-life slide cancel and tumbles (Peter Griffin fall). A fail, not a clean slide. Not a pick. |

**Honest slide verdict after this hunt: NO video anywhere (YouTube, Instagram,
Facebook) shows a real person doing the EXACT Warzone slide — feet-first,
ONE hand on the floor, WEAPON in the other hand, full body visible. Every
real-person slide found is a KNEE-slide with the weapon held two-handed
(aiming). The hand-on-floor asymmetry exists only in the game animation
itself (in-game Warzone footage, pick #5) and in the current in-game clip
(both hands trailing). Keyframe the slide from Caputo (cleanest) + Hollow
Point (rifle in hand) + Warzone timing, and add the planted hand from the
game's own reference — do not wait for a real clip of the exact pose.**

### TACTICAL SPRINT (running with rifle, full kit)

| # | Video | Author | Dur. | Licence | What it shows / vetting |
|---|---|---|---|---|---|
| 6 | https://www.instagram.com/reel/DcauZKsKHiu/ — 100+ yard sprint in full kit | @sunhart_yt (15.7K followers) | 160 s | Standard (IG terms) — reference only | Man in full tactical gear (~30 lbs), tigerstripe camo, plate carrier, helmet. Talking intro, then **third-person run away from camera down a grass path ≈ 14–26 s** (full body, back view), first-person POV run 26–32 s, fires AK then pistol at silhouette targets, returns winded, reviews. Page opened + downloaded + frame-vetted (`ig-sunhart-sheet.png`). Back view + POV cut = keyframe reference, poor mocap input. |
| 7 | https://www.instagram.com/reel/DbGEQCcKExw/ — 150-yard run | @sunhart_yt | — | Standard (IG terms) — reference only | Same series, 150-yard run. Metadata-verified (exists, uploader confirmed); NOT downloaded/frame-vetted. Backup to #6. |
| 8 | https://www.instagram.com/reel/DdkBItmKwZJ/ — 150+ yard sprint, 30+ lbs gear | @sunhart_yt | — | Standard (IG terms) — reference only | Same series, 150+ yard sprint in 30+ lbs gear. Metadata-verified; NOT downloaded/frame-vetted. Backup to #6. |

### DROP-SHOT / PRONE

| # | Video | Author | Dur. | Licence | What it shows / vetting |
|---|---|---|---|---|---|
| 9 | https://www.youtube.com/watch?v=l4bKNAqZP94 — "Tactical Shooting Positions" | Range 11 Tactical | 5:49 | Standard YouTube — reference only | Standing → kneeling → prone, 5 rounds from each position, 50 yd steel target. Metadata-verified (yt-dlp). The standing→kneel→prone transitions are the drop-shot reference. (Earlier VideoMocap pick jwZw43NpT30 Brokos drill remains the cleaner single-shooter drop-shot; this is the parent's pick for the move.) |

### MANTLE / CLIMB OVER A WALL

| # | Video | Author | Dur. | Licence | What it shows / vetting |
|---|---|---|---|---|---|
| 10 | https://www.dvidshub.net/video/955921/18th-military-police-brigade-best-squad-competition | U.S. Army video by Carlos Marquez (DVIDS) | 2:48 | **PUBLIC DOMAIN (U.S. federal government work) — free to use, AI-mocap-legal** | Soldiers on an obstacle course, Oberdachstetten Training Area, Germany, 2025-03-19. DVIDS shot list: 0:12 climbing over obstacle, 0:18 climbing over log (low shot), 0:31 climbing inverted wall, 1:27 climbing obstacle, 1:37 climbing net, 1:44 climbs down net + falls on cushion. Page opened (shot list quoted) + downloaded (4K, 180 MB, `dvids-955921.mp4`) + frame strip checked at 0:12/0:18/0:31/1:27/1:37 (`dvids-mantle-strip.png`). **Best mantle window: 0:12–0:20 (climb over obstacle) or 0:31–0:37 (inverted wall). This is the FIRST legal AI-mocap input found in the whole hunt — run the mantle through Rokoko first, not the slide.** |

### DEATH / COLLAPSE

| # | Video | Author | Dur. | Licence | What it shows / vetting |
|---|---|---|---|---|---|
| 11 | https://www.instagram.com/reel/DOyn7-CERs0/ — "Diary of a FALL GIRL" | Jewelianna Ramos-Ortiz (@karate.jewels, verified, SAG-AFTRA stunt actress) | 16.6 s | Standard (IG terms) — reference only | Professional stuntwoman's staged-fall montage: falls backward into water, lands on a street beside a car, **collapses on a kitchen floor ≈ 4.5–6.5 s** (man steadying her), drops onto a bathroom floor ≈ 6.5–8 s, tumbles down stairs ≈ 8–9.5 s, then slow-mo replays. Page opened + downloaded + frame-vetted (`ig-fallgirl-sheet.png`). Montage with cuts, multiple locations, second person in the kitchen shot, medium/close framing — good visual reference for how a body collapses, POOR for AI mocap. (Earlier VideoMocap pick rMds59dFM8I judo side-fall remains the cleaner single-person collapse reference.) |

### ADS / IDLE / RIFLE DRILLS / MOVEMENT

| # | Video | Author | Dur. | Licence | What it shows / vetting |
|---|---|---|---|---|---|
| 12 | https://www.youtube.com/watch?v=kUH84f34nz0 — "Ronin Training Remix: Combat Rifle Drills with Green Beret Tu Lam" | Ronin Tactics Inc | 23:21 | Standard YouTube — reference only | Combat rifle drills, stance, high compressed ready, movement. Metadata-verified (yt-dlp). |
| 13 | https://www.youtube.com/watch?v=ng4DofEr1IA — "The Yankee Hostile Drill" | Instructor Zero | 3:50 | Standard YouTube — reference only | Movement + shooting. Metadata-verified (yt-dlp). |
| 14 | https://www.youtube.com/shorts/teoDcbe9u3A — "VTAC 9-Hole Barricade Drill in Body Armor (Team Runs)" | Freedom Fighters Co (SARGE) Kyle Femath | 2:57 | Standard YouTube — reference only | Positional shooting under pressure. Metadata-verified (yt-dlp). |
| 15 | https://www.youtube.com/watch?v=XgCiKBr0Enw — "D.O.P.E. Drill OTM (Pistol slide gets shot off of Beretta)" | Garden2Guns | 29:55 | Standard YouTube — reference only | Rifle + pistol dynamic drill. Metadata-verified (yt-dlp). |
| — | https://www.youtube.com/shorts/T9b6laxKY78 — Warzone slide-cancel clip | Lalaskii | 38 s | Standard YouTube — reference only | In-game Warzone slide-cancel clip. Metadata-verified. Timing reference only. |

### JUMP — NEW CANDIDATE (gap partly closed)

No clean single-take video of a person doing a plain jump (with or without a
rifle) was found on YouTube/Instagram/Facebook that meets the mocap criteria
(one person, full body, good light, minimal cuts, static camera). The earlier
VideoMocap pick (StormFreerun "Basic Landing Tutorial", fRenDRUjtyU, 4:58)
remains the jump/landing reference. NEW public-domain candidate found:

| Video | Author | Dur. | Licence | What it shows / vetting |
|---|---|---|---|---|
| FC-11 Obstacle Course B-Roll Part 1 (2011) — https://findanyfootage.com/films/fc-11-obstacle-course-b-roll-part-1-2011 (Wikimedia Commons) | U.S. military B-roll, Fuerzas Comando 2011 | ~5:51 total | **PUBLIC DOMAIN — free to use, AI-mocap-legal** | Shot-by-shot index (page opened, shots quoted): **shot 609383, 3:55.6–4:02.7 (7.1 s): soldiers running and leaping over low obstacles** — closest to a plain running jump; **shot 609390, 4:32.7–4:43.2 (10.5 s): soldier jumping over a wooden obstacle wall**; shot 609371, 1:51.8–2:01.7: soldier jumping DOWN from an elevated frame (jump-down + landing). Find Any Footage offers a trimmed MP4 per shot. Full reel NOT downloaded; candidate, not a verified pick — download shot 609383 first and frame-check it before any Rokoko run. |

### Mocap-prep summary (best clip + window per move)

| Move | Best clip | Window | AI-mocap? |
|---|---|---|---|
| Slide | Caputo IG DSDVEpSj8C1 (cleanest third-person slide) + Hollow Point DfcjzDiMBe1 (rifle in hand) + Warzone MUbSk8GJQgg (timing) | Caputo 3.5–6.0 s (slow-mo — re-time); HP1 2.0–3.5 s | NO — all Standard licence. Hand-keyframe. |
| Tactical sprint | sunhart DcauZKsKHiu | 14–26 s (third-person run, back view) | NO — Standard licence. Hand-keyframe. |
| Drop-shot / prone | l4bKNAqZP94 (transitions) / Brokos jwZw43NpT30 (cleaner) | l4bKNAqZP94: standing→kneel→prone sequence (pin exact seconds on re-watch) | NO — Standard licence. Hand-keyframe. |
| Mantle | **DVIDS 955921** | **0:12–0:20 (climb over obstacle) or 0:31–0:37 (inverted wall)** | **YES — public domain. First Rokoko run.** |
| Death / collapse | karate.jewels DOyn7-CERs0 (kitchen collapse 4.5–6.5 s) / Ruustic rMds59dFM8I (cleaner) | Kitchen collapse 4.5–6.5 s | NO — Standard licence. Hand-keyframe. |
| Jump | FC-11 shot 609383 (running leap) / StormFreerun fRenDRUjtyU (landing) | FC-11 3:55.6–4:02.7 | FC-11 YES (public domain, once frame-checked); StormFreerun NO. |
| ADS / drills | kUH84f34nz0 / ng4DofEr1IA / teoDcbe9u3A / XgCiKBr0Enw | Per-drill segments (pin on re-watch) | NO — Standard licence. Hand-keyframe. |

Rokoko route (from `out/video-mocap-test.md` §3, unchanged): trim the clip to
the single move (slide ≈ 1–2 s, mantle ≈ 2–3 s; full body in frame the whole
time; 720p+), keep the licence evidence with the clip, sign in to Rokoko
Create (free Starter — account needed, do not create one on the owner's
behalf without his go-ahead), Vision AI → upload trimmed clip → process
(30 s/month free allowance), export FBX with the **Mixamo skeleton preset**,
download the FBX the same day (1-month cloud storage on free), Blender
cleanup (expect foot/ground penetration and hand jitter on ground-contact
moves; clean the hand contact and the weapon arm), retarget to the 72-joint
Cinevva rig (`mixamorig_*` bones; rig MD5 above), import into Godot.
**The Rokoko upload is a BROWSER step — no subagent can do it. It is NOT
done; it waits on the main agent.** Plask free is NON-COMMERCIAL — never use
it for this game. DeepMotion free is also non-commercial — never use it.
## Universal Animation Library 1 (Standard) — ADOPTED 2026-12-06 (Patrick's decision)
- Source: references/universal-animation-library/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb (7.6 MB, non-root-motion, Godot-native). _RM variants NOT used.
- File used: assets/characters/character-ual-standard.glb (MD5 3c58e6b67e0c1ef7fa30eb5267becd86).
- Licence: CC0 1.0 Public Domain — commercial use OK, no attribution needed. Models by @Quaternius.
- Rig: 65-joint skeleton (root, pelvis, spine_01/02/03, neck_01, Head, clavicle/upperarm/lowerarm/hand + full fingers, thigh/calf/foot/ball), 43 animations. Verified in Godot 2026-12-06 (Stream B): 65 bones + 43 animations load; AnimationPlayer is a direct child of the rig root; rest pose is T-pose, pelvis 0.92 m, toes face +Z.
- Role: MAIN source material alongside UAL2 (BUILD 11). Base locomotion (Walk, Jog_Fwd, Sprint, Crouch_Fwd/Idle, Jump_Start/Loop/Land, Death01, Pistol_*).
## Universal Animation Library 2 (Standard) — ADOPTED 2026-12-06 (Patrick's decision)
- Source: ~/workspace/user/files/Universal_Animation_Library_2_Standard__2_j2qr.zip (18.7 MB), extracted at references/universal-animation-library-2/Universal Animation Library 2[Standard]/
- File used: Unreal-Godot/UAL2_Standard.glb (8.1 MB, non-root-motion, Godot-native). _RM variants NOT used.
- Licence: CC0 1.0 Public Domain — commercial use OK, no attribution needed. Models by @Quaternius.
- Rig: SAME 65-joint skeleton as UAL1 (identical joint names) — UAL1 + UAL2 animations interchangeable on one rig. Combined library = 86 animations (85 unique — A_TPose is in both).
- Key additions over UAL1: Slide_Start, Slide_Loop, Slide_Exit (full slide sequence), ClimbUp_1m (mantle/climb), LayToIdle (lying down / prone), NinjaJump_Start/Land, Hit_Knockback, Melee_Hook.
- Role: MAIN source material alongside UAL1 (BUILD 11). Gap states remaining: rifle ADS/reload, tac sprint (procedural), prone walk/crawl, dolphin dive.
## PvP arena map assets (BUILD 12 Stream D) — ADOPTED 2026-12-07
- **KayKit City Builder Bits 1.0** — town base (buildings + roads + street props). Source: `references/free-buildings/kaykit-city-builder-bits-1.0.zip` (958,876 bytes). Files used: `assets/props/kaykit-city-builder-bits/` (gltf + .bin + `citybits_texture.png`, one shared 1024 atlas). Licence: CC0 1.0 Public Domain — commercial use OK, no attribution needed. Models by KayKit. Role: 8 solid buildings (separate instances, no interiors in BUILD 12) + 1 road crossing tile. Loaded at runtime via `GLTFDocument` (`scripts/arena_pvp.gd`, `_gltf_template`).
- **Zombie Quarantine Streets** (3DAssets.dev) — military cover kit. Source: `references/free-buildings/zombie-quarantine-streets/models/` (52 GLBs, 477,456 bytes, 8,304 triangles total). Files used: `assets/props/zombie-quarantine-streets/` (51 converted GLBs + README.md; starter-scene.glb NOT used). Licence: CC0 1.0 Public Domain — commercial use OK, no attribution needed. Conversion: the source GLBs list `KHR_mesh_quantization` in `extensionsRequired`, which Godot 4.7 rejects (parse error 43); `tools/convert_zombie_glb_d.py` drops ONLY that key from the JSON chunk (geometry/materials unchanged) — see the README in that directory. Role: checkpoint gate, guard booth, searchlight watchtower, sandbags, jersey barriers, container barricade, overturned bus, burned car.
- **Poly Haven Clean Asphalt 1K** (`clean_asphalt`, by Dimitrios Savva) — ground/street texture. Source: `https://polyhaven.com/a/clean_asphalt`, direct file `https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/clean_asphalt/clean_asphalt_diff_1k.jpg` (697,630 bytes, MD5 `7edccb95cbf72e63889baade8455f9e5`). File used: `assets/textures/polyhaven/clean_asphalt_diff_1k.jpg`. Licence: CC0 1.0 Public Domain. Role: the 4 m asphalt street ring (N-S at x=+/-14, E-W at z=+/-14).
- **NOT used (dropped):** Quarantine Zone 3D Lite (itch.io) — the page puts up a Cloudflare human check that rejects the cloud browser, so no file ever landed; the Lite pack also does NOT include the Godot 4 GridMap MeshLibrary (Full pack only, $9.00). Kenney Commercial + Suburban packs — NOT mixed into this map (different style family; see `free-building-map-assets.md`).
- Ground/wall detail not covered by the above is procedural, generated in code (`scripts/arena_pvp.gd` texture library: ground slabs/cracks, block walls, wood, barrel metal, hazard stripes, sandbags, steel plate) — no third-party source.

## Rifle/climb/dive retarget to UAL (ENGINE-SPEC Step 2, 2026-12-11)
- Output: `assets/characters/rifle_library_ual.tres` (13 clips), built by
  `tools/retarget_weapon_ual.gd` (adapted from the proven BUILD 11
  `tools/retarget_strafe_ual.gd` correction math; 30 Hz sampling,
  rest-pose correction C = Rs^-1 * Rt, pelvis trend stripped on
  locomotion/climb clips so root motion stays off).
- Sources (already in repo, nothing downloaded): weapon_library.tres
  ads_idle/ads_walk/ads_strafe/hipfire/reload/weapon_swap/knife_swing/
  grenade_throw/tac_sprint via the Cinevva wz-adjusted rig as source
  skeleton; extra_library.tres Climb Up/Climb Down/Climb Idle/dive via
  the Mixamo full16 rig (the strafe retarget's source rig).
- Licence/provenance: see CREDITS.md entry of the same date and the
  "Character rig + animation clips" section above (Cinevva CC0;
  Mixamo-origin weapon set free-commercial-in-game, no raw
  redistribution). No CC0/CC-BY rifle set was sourced externally this
  step; the in-repo retarget was the instructed route.
- Still missing on UAL (no source clip in repo, not faked): prone crawl,
  standing backward locomotion. Ladder down clip is retargeted
  (ladder_down) but playback currently uses ladder_up for both
  directions (direction-aware playback is Step 4 remote-state work).

## GunData / effects (ENGINE-SPEC Step 3, 2026-12-11)
- No new external assets. GunData .tres (resources/guns/) migrate the
  existing tuned numbers; per-gun audio fields point at the existing
  shared shot.ogg/reload.ogg (see audio/README.md) with per-gun pitch.
- Impact decal texture, shell casing mesh, projectile mesh and the
  dry-fire click are original and generated in code
  (scripts/effects_manager.gd, scripts/audio_manager.gd).
- Attachment meshes: none sourced yet — AttachmentData.mesh_scene is
  optional data, empty until a CC0/CC-BY mesh is chosen. No
  placeholder meshes shipped.

## WorldModel / hitboxes / ItemDB (ENGINE-SPEC Step 4, 2026-12-11)
- No new external assets. Slot meshes are a runtime dominant-bone
  split of the CC0 UAL mannequin (same skin/skeleton); outfit
  materials are original data (`resources/outfits/`). hair_helmet /
  backpack geometry is absent (no clean-licence part in repo or
  user files; unlicensed operator GLBs deliberately not used) —
  data seam only via OutfitData.slot_mesh_paths.
- Hitboxes, snapshot interpolation, LOS/LOD, audio radii and the
  ItemDB registry are original code. Gunshot/reload/mantle radii
  (120/40 suppressed/15/12 m) are own tuning; footstep radii are
  the spec's 20/35/8/25 m.

## Garbaj FPS controller (2026-12-11, Patrick's order)
- **godot_updated_fps_controller** by **Garbaj**, licence **MIT**
  (Copyright (c) 2021 Garbaj), source
  https://github.com/GarbajYT/godot_updated_fps_controller.
  `FPS_controller_4.0/FPS.gd` movement logic integrated direct as
  the character controller core in `scripts/player_movement.gd`
  (InputFrame-driven, 13-state SM on top); verbatim-vs-adapted
  record is in that file's comments. MIT notice in code header +
  CREDITS.md.
