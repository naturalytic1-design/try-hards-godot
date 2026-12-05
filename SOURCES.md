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
