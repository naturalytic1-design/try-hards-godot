# AAA graphics guidance — audit + implemented subset (2026-12-22)

Branch `aaa-graphics-dec22`. Scope split with parallel workers:
ORM/trim (`aaa-orm-trim`), renderer/lightmap decision
(`aaa-renderer-lightmap`), LOD/MultiMesh/pooling
(`aaa-perf-lod-pool`, landed 0a11846) were NOT duplicated here.

## Already present on main (verified, not rebuilt)

- **ACES + fog**: `GraphicsAAA.make_world_environment` — ACES,
  exposure/white point, adjustment grade, depth+height fog with
  sun scatter, photographed HDRI sky, SSAO+glow High only.
- **Baked lighting**: shadowless baked sun; sun footprints +
  contact AO baked into ONE merged vertex-alpha mesh
  (`add_static_gi`, 1 draw). LightmapGI baking needs
  RenderingDevice hardware + UV2 on every map mesh — impractical
  headless and for a procedurally merged map; vertex AO (below)
  is the substitute.
- **Reflection probe**: one baked-once `ReflectionProbe`
  (UPDATE_ONCE, box projection), off on Low.
- **Decals**: merged signage/grime/oil/puddle decal quads in the
  static merge; pooled bullet-impact + blood decals in
  EffectsManager (capped, oldest reused, off on Low).
- **Renderer**: Compatibility (`gl_compatibility`, both desktop
  and mobile keys) — correct for a low-end 2019 phone: Mobile
  (Vulkan) risks driver black-screens on that class of GPU and
  buys SSAO/glow quality the tiers already gate; export preset
  untouched, `vram_texture_compression/for_mobile=true`.
- **Render scale tiers**: 0.50 / 0.70 / 1.0 world 3D scale,
  bilinear only, adaptive step-down (`FeelAdaptiveQuality`).
- **Texture compression**: `import_etc2_astc=true` project-wide.
- **LOD / MultiMesh / pooling**: visibility ranges, merged static
  map (2,492 meshes → 12 draws), MultiMesh groups in ArenaPvP,
  pooled tracers/muzzle/casings/particles/decals (zero hot-path
  allocation).

## Implemented here (highest-impact remaining gaps, zero cost)

1. **Split-tone grade LUT** (`GraphicsAAA.grade_lut`): real
   16³ `ImageTexture3D` generated at runtime — cool teal-grey
   shadows, warm-neutral highlights, gentle toe/shoulder on top
   of ACES. Rides the existing adjustment pass at every tier; 2D
   HUD is drawn after and stays ungraded. A 256×16 Texture2D
   strip in this slot is read as a 1D gradient and scrambles
   channels (probe-measured: green quad rendered red) — hence
   Texture3D slices.
2. **Baked vertex AO** (`GraphicsAAA.vertex_ao`, applied in the
   tint-bake static merge): vertical faces darken toward the
   ground plane (0.74 at contact → 1.0 by 1.15 m), down-facing
   overhangs darken to 0.80, up-facing verts exempt. This is
   the wall-base occlusion the ground-plane baked-shadow mesh
   cannot reach. No extra draws, tris, or passes.

## Evidence

- Census (Medium tier capture, xvfb/llvmpipe, NOT device):
  before and after identical — 13 mesh surfaces, 114,538 tris,
  13 draw calls in frame. The change is pure shading.
- Pixel diff before→after: mean |diff| 5.2–6.9/255, 30–42% of
  pixels move >8 — visible grade/AO shift, no geometry change.
- Renders: `tools/aaa_graphics_dec22_capture.tscn -- before|after`
  (3 fixed cameras). Personally viewed: container bases now sit
  in a contact gradient instead of floating on the wash, shadows
  read cooler against warm sunlit tops. Honest score vs
  CODM/Warzone stills: ~6.5 → ~6.7/10. Remaining tells are asset
  level (flat container sides, grey sky, ground wash), not grade.

## Gaps left

- ORM packed maps / trim sheets, LightmapGI bake, renderer
  re-decision: parallel branches above.
- True per-face AO subdivision (box faces interpolate corner to
  corner); a subdivided base band would tighten the gradient.
- Second reflection probe for interiors/Dry Dock hall.
