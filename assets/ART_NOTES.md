# Art notes — sourced models and textures in use

Provenance and licences for everything below are recorded in
`SOURCES.md` and credited in `CREDITS.md`. Godot forward is -Z; models
sit on y = 0 unless noted.

## Third-person rifle prop

- File: `res://assets/weapons/rifle-quaternius-zombie.glb`
  (+ `rifle-quaternius-zombie_0.png`, the embedded atlas texture the
  importer extracted — keep it beside the GLB).
- Quaternius, CC0. 2,103 tris, one mesh, one textured material.
- As imported: 0.127 (X) x 0.576 (Y) x 1.820 (Z) m, muzzle at +Z,
  stock at -Z, origin at the bottom of the magazine.
- Use (`scripts/character_animation.gd`): `scale = Vector3(0.5, 0.5, 0.5)`
  gives a 0.91 m rifle; `rotation.y = PI` faces the muzzle to -Z.
- The paint is the Quaternius "zombie" scheme baked into the atlas;
  recolouring means editing the PNG or overriding the material.

## Map textures and sky

- Poly Haven CC0 PBR sets in `assets/textures/polyhaven/` (512 px
  albedo/normal/roughness derivatives): `container` (rusty painted
  metal, tinted per container), `planks` (crates), `asphalt` (ground),
  `concrete` (barriers/perimeter), `diamond` (diamond plate), plus
  `clean_asphalt_diff_1k.jpg` for the street texture in
  `scripts/arena_pvp.gd`. Loaded by `scripts/arena_neon.gd` and
  `scripts/graphics_aaa.gd` with triplanar UVs, tinted per use.
- Arena ground (visual3, 2026-12-21): Poly Haven Road Damaged
  (Dimitrios Savva, CC0) 1K diff/normal + 512 rough as base at ~4.3 m
  tile (desaturated/contrast diff derivative), Asphalt 07
  (Charlotte Baglioni, CC0) 512 detail normal on UV2 ~1.1 m tile. ETC2+mips, ~2.0 MB + ~0.5 MB;
  1024 cap exception documented in test_texture_vram_imports.
- Sky: `assets/sky/kloofendal_puresky_1k.exr` (Poly Haven "Kloofendal
  48d Partly Cloudy (Pure Sky)", CC0, 1K HDR converted to EXR), loaded
  as the panorama sky in `scripts/graphics_aaa.gd`.

## Dressing props

- `assets/iron-rift/models/sandbags.glb` and
  `assets/iron-rift/models/jersey_barrier.glb` (Iron Rift package,
  AI-generated/Tripo) are placed outside the arena walls by
  `scripts/iron_rift_dressing.gd`, scaled to a target height from their
  measured AABB, with shadows off and no collision.
