# ART NOTES — sourced models (Art stream, 2026-12-05)

Every model below is CC0, imported clean in Godot 4.7.2, and rendered to
`out/art-<name>.png` by `tools/probe_art_assets.gd` (textures resolve, no
pink/white). All sizes are the AABB **as imported** (what Godot reports
after the import, not the raw glTF numbers — the Cinevva conversions
re-centre/re-scale some models). All models sit on y = 0 (origin at the
bottom) except where noted. Godot forward is -Z.

## Guns — for the Gun stream (`scripts/viewmodel.gd`)

### Rifle — AK replacement
- File: `res://assets/weapons/rifle-quaternius-zombie.glb`
  (+ `rifle-quaternius-zombie_0.png`, the embedded atlas texture the
  importer extracted — keep it beside the GLB).
- 2,103 tris, 110 KB. One mesh, one textured material.
- As imported: 0.127 (X) x 0.576 (Y) x 1.820 (Z) m. **Muzzle at +Z,
  stock at -Z** (verified from vertex cross-sections: the +Z end is a
  0.06 x 0.06 m square = barrel tip; the -Z end is 0.26 m tall = stock).
- Use: `scale = Vector3(0.5, 0.5, 0.5)` -> 0.91 m long, 0.29 m tall,
  0.064 m wide (a real AK is ~0.88 m). `rotation.y = PI` so the muzzle
  faces -Z. After that, the muzzle tip sits at z = -0.455 — almost
  exactly where the procedural gun's `muzzle` node is (-0.46).
- Origin: y = 0 is the bottom of the magazine; the grip is near the
  middle of the length. The rail top is the highest point.
- Look: railed handguard, curved mag, stock, barrel + muzzle. Paint is
  the Quaternius "zombie" scheme (orange stock, red underbarrel, grey
  metal) — the atlas is baked, so recolouring means editing the PNG
  or overriding the material; use as-is unless the lead wants gunmetal.
- This is the one model that clearly beats the procedural gun: real
  rails, a real curved magazine and a round barrel with a muzzle, at
  2.1k tris.

### Pistol — Glock replacement (optional)
- File: `res://assets/weapons/pistol-kenney.glb`
- 350 tris, 24 KB. Two meshes, four flat-colour materials (no texture).
- As imported: 0.057 x 0.230 x 0.295 m. **Muzzle at +Z, grip/rear at
  -Z** (the -Z end is 0.226 m tall = grip; the +Z end is 0.069 m =
  muzzle with the barrel ring).
- Use: `scale = Vector3(0.68, 0.68, 0.68)` -> 0.20 m long, 0.156 m
  tall (a real Glock 17 is ~0.20 m). `rotation.y = PI` so the muzzle
  faces -Z. Origin y = 0 is the grip bottom.
- Honest note: it reads as a pistol, but it is pale grey-blue and
  fairly plain — a modest upgrade over the procedural Glock, not a
  dramatic one. Gun stream decides; the rifle is the priority.

## Map props — for the Map stream (`scripts/arena_pvp.gd`)

Kenney GLBs reference their pack atlas by relative URI
(`Textures/colormap.png`). **Do not move a GLB without its `Textures/`
folder** or the model loads untextured. Each atlas is a 512x512 PNG,
7-12 KB. Collision stays procedural (keep the existing Box/Cylinder
shapes + footprints; these are visual swaps only).

### Crate — replaces the arena crate boxes
- File: `res://assets/props/kenney-platformer-kit/crate-strong.glb`
  + `kenney-platformer-kit/Textures/colormap.png`
- 428 tris, 42 KB. Metal corner posts + orange wood panels with
  diagonal bracing; reads as a real cargo crate.
- As imported: 0.6 x 0.6 x 0.6 m cube, origin centred in X/Z, y = 0
  at the bottom.
- Use: `scale = Vector3(2.0, 2.0, 2.0)` -> 1.2 m cube, matching the
  arena crates (1.1-1.5 m). Any Y rotation (all faces identical).

### Barrel — replaces the arena barrel cylinders
- File: `res://assets/props/kenney-survival-kit/barrel.glb`
  + `kenney-survival-kit/Textures/colormap.png`
- 412 tris, 34 KB. Orange oil drum with a grey band + cap.
- As imported: 0.237 m diameter x 0.344 m tall, origin centred, y = 0
  at the bottom.
- Use: `scale = Vector3(4.2, 3.05, 4.2)` -> 1.0 m diameter x 1.05 m
  tall, matching the arena barrels (radius 0.5, height 1.05). Or
  uniform 3.05 for a slimmer 0.72 m drum. Keep a CylinderShape3D
  (radius 0.5, height 1.05).

### Barrier — replaces the low yellow barrier boxes
- File: `res://assets/props/kenney-city-kit-roads/construction-barrier.glb`
  + `kenney-city-kit-roads/Textures/colormap.png`
- 60 tris, 6.6 KB. White concrete jersey barrier with a slot.
- As imported: 0.105 (X) x 0.119 (Y) x 0.225 (Z) m — **long axis is
  Z**, y = 0 at the bottom.
- Use: `scale = Vector3(5.7, 10.1, 10.7)` -> 0.6 x 1.2 x 2.4 m,
  matching the arena barriers (2.4 long, 1.2 high, 0.6 thick).
  `rotation.y = PI / 2` for the E/W barriers (long axis along X).
  White concrete as-is; tint to hazard yellow with a material
  albedo override if the lead wants the old look (the atlas region
  is near-white, so an albedo multiply tints cleanly).

### Tower — structure piece / landmark
- File: `res://assets/props/kenney-pirate-kit/tower-complete-small.glb`
  + `kenney-pirate-kit/Textures/colormap.png`
- 650 tris, 58 KB. Crenellated stone tower with a door; stone-grey,
  matches the fort's stone.
- As imported: 3.35 x 6.79 x 3.66 m, y = 0 at the bottom — **already
  arena-sized, scale 1.0** (0.75 -> 5.1 m tall if the lead wants it
  lower than the 4 m perimeter walls it currently tops).
- Use: one landmark, e.g. a corner or mid-edge, as a second vertical
  accent beside the central fort. Solid (no interior); collision a
  ~3.4 x 3.7 m box. Door faces roughly +Z — Map to rotate as needed.
  Do NOT put it on a spawn sightline without re-checking the
  sightline test.

## Character variation — NONE sourced (deliberate)
No free character model was added. The existing rig
(`character-cinevva-wz-adjusted.glb`, 72 joints, 83 clips) is
Warzone-adjusted and all clips are keyed to it; the known CC0
alternatives (KayKit Adventurers, Quaternius Ultimate Animated
Character Pack) use different skeletons and would need all 83 clips
re-targeted for no proven gain (see SOURCES.md, Anim stream). The
only clean swap is a different **Mixamo** character (same
`mixamorig_*` bone names), which needs a Mixamo download behind an
Adobe ID login — not available to this stream. If the lead wants
enemy variety later: download a second Mixamo soldier, swap the mesh
onto the existing skeleton, keep the clip libraries untouched.
