# AAA graphics in Godot (Compatibility, mobile)

Realistic AAA on a phone is baked/static lighting + PBR materials +
a film grade + aggressive culling, which is how CODM/Blood
Strike-class games ship. Mapped to Godot:

## Compatibility standard
- Has: Disney PBR, sky IBL ambient/reflections, ReflectionProbe
  (2/mesh), depth/height fog, ACES/AgX tonemapping, glow
  (simplified), SSAO (4.7), occlusion culling, visibility-range
  LOD, ETC2/ASTC VRAM compression.
- Has not: SDFGI, VoxelGI, SSR, SSIL, volumetric fog. Do not
  design around them; they silently do nothing on the phone.
- MSAA + 3D render scaling stay OFF (black screen on Mali,
  Godot #126228 — verified on device 2026-12-17).

## Implemented (`scripts/graphics_aaa.gd`)
- PBR triplanar world-UV materials: asphalt ground (Poly Haven
  CC0), weathered painted-steel cover, rust strips; albedo +
  normal + ORM (AO/roughness packed), constant texel density,
  anisotropic filtering, ETC2/ASTC + mipmaps on the PBR imports.
- ACES tonemap, exposure/contrast/saturation grade, photographed
  Poly Haven sky (Kloofendal 48d partly cloudy, pure-sky variant,
  CC0) with sun disk, sky ambient + reflections.
- Depth+height fog with sun scatter (aerial perspective), tiered
  off on Low.
- Glow (emissive only) + SSAO on Medium+High, off on Low, via
  FeelAdaptiveQuality.apply_level (adaptive steps move post).
  Low ambient is a flat sky-bounce colour (energy 1.28, reflections
  off); Medium/High use sky ambient (1.88 / 1.30).

## Sun: baked, no dynamic shadow map
The sun is baked on every tier: `shadow_enabled = false`, warm key
energy 2.55, diffuse shading stays. Static sun-shadow footprints
and contact AO are baked into one merged unshaded mesh
(`GraphicsAAA.add_static_gi`, 1 draw call): each block's footprint
is the convex hull of its rect and the rect projected along the sun
direction (yaw -35°, pitch 42°) by its top height, drawn as a soft
penumbra hull (grown 0.45 m, alpha 0.10) under a core hull
(alpha 0.24), plus a contact-AO quad (alpha 0.30) where a solid
block meets the ground. Characters ground on blob shadows.
A baked-once ReflectionProbe (128) carries static reflections.
Map meshes carry visibility-range LOD (95 m end, 8 m fade margin).
The settings GFX page states the standard: SUN SHADOWS: BAKED.

## Map geometry standard
Cover is real geometry, not flat boxes: one shared corrugated
container mesh (6.1 x 2.6 x 2.44 m unit, ribbed long sides, door
end with locking bars, corner posts, top rails, ~350 tris,
`ArenaNeon.container_mesh()`) is instanced at every container
placement, so the whole container set shares one mesh resource.
Static geometry merges per material — draw calls, not tris, are
the mobile cost. ORM-packed 1K textures max (2K hero only), LOD
meshes on props.

Sources: Godot renderer overview + LightmapGI docs
(docs.godotengine.org/en/stable/tutorials/rendering/renderers.html,
.../3d/global_illumination/using_lightmap_gi.html).
