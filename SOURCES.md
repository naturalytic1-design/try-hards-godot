# SOURCES.md — Try Hards asset + research sources

## Art / models

- **First-person gun (viewmodel): procedural, no external art.**
  `scripts/viewmodel.gd` builds the AK / MP5 / Glock from tapered prisms
  and cylinders in code. No model file, texture, or copied mesh is used.
- **No Kenney / Quaternius gun model is used.** Evaluated for BUILD 9
  (Gun stream): a free licensed pack would still need per-weapon
  proportion work (AK vs MP5 vs Glock) and an import that must survive
  the Compatibility (OpenGL ES) renderer on Android, while the
  procedural gun already matches the three weapons' proportions and
  costs nothing to load. If a future pass wants a sourced model, record
  its exact URL + licence here first.

## Code / numbers research (licences as noted in `scripts/viewmodel.gd`)

- COBRA FPS Feelkit — `Feel_Arcade.tres` numbers (MIT).
- Jeh3no `Godot-simple-FPS-weapon-system` — WeaponResource layout (MIT).
- BoomerShooter `Player.gd` — sprint/ADS FOV shape.
- gdquest-demos `godot-4-FPS-arms` — SubViewport viewmodel structure,
  sway-from-angular-velocity pattern (code MIT; art CC-BY-NC-SA 4.0 —
  **art never copied**).
- Bukkbeek `GodotFPS-Template` `weapon.gd` — ADS FOV 60, hip/ADS positions.

## Map stream (PvP arena, 2026-12-05)

- **PvP arena (`scripts/arena_pvp.gd`): procedural, no external art.**
  All geometry, materials and the concrete ground texture are generated
  in code (seeded, deterministic). No model file, texture, or copied
  mesh is used. No licence needed.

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
