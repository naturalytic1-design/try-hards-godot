# AAA graphics in Godot (Compatibility, mobile) — Patrick 2026-12-17

Realistic AAA on a phone is not real-time GI. It is baked/static
lighting + PBR materials + a film grade + aggressive culling, which
is how CODM/Blood Strike-class games ship. Mapped to Godot:

## What Compatibility has / has not
- Has: Disney PBR, sky IBL ambient/reflections, ReflectionProbe
  (2/mesh), LightmapGI *rendering* (baking needs RenderingDevice
  hardware + UV2), depth/height fog, ACES/AgX tonemapping, glow
  (simplified), SSAO (4.7), shadow cascades, occlusion culling,
  visibility-range LOD, ETC2/ASTC VRAM compression.
- Has not: SDFGI, VoxelGI, SSR, SSIL, volumetric fog. Do not
  design around them; they silently do nothing on the phone.
- MSAA + 3D render scaling stay OFF (black screen on Mali,
  Godot #126228 — verified on Patrick's phone 2026-12-17).

## Implemented (`scripts/graphics_aaa.gd`)
- PBR triplanar world-UV materials: asphalt ground (Poly Haven
  CC0), weathered painted-steel cover, rust strips; albedo +
  normal + ORM (AO/roughness packed), constant texel density.
- ACES tonemap, exposure/contrast/saturation grade, procedural
  sky with tight sun disk, sky ambient + reflections.
- Depth+height fog with sun scatter (aerial perspective).
- Glow (emissive only) + SSAO, tiered Low off / Medium+High on
  via FeelAdaptiveQuality.apply_level (adaptive steps move post).
- Sun: warm key 2.05, shadow blur/bias/normal-bias, split tuning,
  pancaking; cascades/atlas still from the quality profile.
- Static-GI substitutes: baked-once ReflectionProbe (128),
  baked-AO contact-shadow quads under cover, ArrayOccluder boxes
  + occlusion culling on, visibility-range LOD (95 m fade) on map
  meshes, anisotropic filtering 4x, ETC2/ASTC + mipmaps on the
  PBR/asphalt imports (asphalt was uncompressed, no mips).

## Next map (Shipment-style, sunlit) must bring
- UV2 + LightmapGI bake on desktop (indirect only, sun stays
  real-time for dynamic shadows), light probes for characters.
- ORM-packed 1K textures max (2K hero only), LOD meshes on props,
  merged static geometry per material (draw calls, not tris, are
  the mobile cost), occluders on buildings.
- Real geometry detail (containers, crates, barriers with bevels)
  — materials/grade cannot fix flat boxes; the neon map's shape
  is the remaining casual read, not the renderer.

Sources: Godot renderer overview + LightmapGI docs
(docs.godotengine.org/en/stable/tutorials/rendering/renderers.html,
.../3d/global_illumination/using_lightmap_gi.html).
