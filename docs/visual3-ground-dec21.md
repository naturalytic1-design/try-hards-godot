# Visual3 worker A — ground/shadow softening + CC0 asset pivot (2026-12-21/22)

Scope: `scripts/graphics_aaa.gd` (baked shadow/contact),
`scripts/arena_neon.gd` (ground material/grid, soft stains,
markings, washes), new CC0 textures, cap-test exception,
credits/sources/art-notes. No layout/collision/spawn/navmesh
change. No yellow, no placeholders.

## Design reference
Existing generated yard still
(`try-hards-visual-redo/reference/`): dark cracked asphalt with
large tonal patches, worn white lines, wet sheen, long soft
shadows. Baseline redo4 defects: stepped chevron shadow slabs,
flat brown-grey ground, speckled oil dots, hard tar rectangles.

## Shadow/contact (vertex-alpha, 1 draw as before)
- Stepped flat-alpha polygons (4 penumbra + core + 3 contact)
  replaced by concentric offset rings with matching shared-edge
  vertex alphas: core 0.42 fading per-vertex toward the shadow
  tip, penumbra width 0.85–1.55 m by caster height, contact
  seam 0.30 fading to 0 at ~1 m. No band exists to see.
- BakedLighting tris 2,320. Still one merged unshaded mesh.

## Ground asset pivot (Patrick: assets problem, not AAA tuning)
Old ground was Poly Haven Asphalt 03 desaturated at 512 —
measured albedo std 0.019 (a flat sheet). Candidates evaluated
at 1K from Poly Haven (all CC0 1.0, licence verified at
polyhaven.com/license; authors in CREDITS.md):
- Asphalt 02 (Rob Tuytel): grey tar cracks, std 0.091 — thin
  cracks erased by aniso-2 grazing-angle mip blur in render.
- Road Damaged (Dimitrios Savva): cracked/patchy/pothole-worn,
  large features survive mip blur — **chosen as base**.
- Asphalt 07 (Charlotte Baglioni): fine granular — detail normal.
Shipped: Road Damaged diff+normal 1024 (desaturated/contrast
diff derivative, mean 0.23), rough 512, detail mask 512
(scaled rough), Asphalt 07 normal 512 on UV2 (~1.1 m tile,
base self-mix). ETC2+mips ~2.5 MB total; 1024 diff/normal is a
documented exception to the 512 world cap (ground fills half
the screen; Low tier mip-bias halves it) in
`test_texture_vram_imports.gd`.
Props evaluated and rejected on tri budget: Poly Haven
Barrel_01 2,682 tris, barrel_03 1,473, concrete_road_barrier
80,776, crates 5–23k — photogrammetry props do not fit a 2019
phone next to the existing procedural cover. No prop shipped.

## Soft decals (paint-family vertex alpha, same merged draw)
- Oil speckle atlas decals (ground spots, under-box wash,
  barrier faces, perimeter plinth, Dry Dock oil specs) replaced
  by irregular soft-rim stain discs / vertical grime washes.
- Tar rectangles -> soft stains; dirt strips and paint dashes
  -> alpha-feathered strips (worn ends, no hard rectangle).
- Ground/apron: subdivided grid with large-scale vertex-colour
  albedo variation (rotationally symmetric), apron shares the
  asphalt material/draw.

## Root-cause find (iterations v3ground1–5 invalid)
Custom grid/stain/strip meshes were wound back-facing in Godot
convention and backface-culled: renders showed fog-colour
"ground" and identical hashes across texture swaps. Fixed
winding; v3ground6 onward is the real surface. Lesson: hash
compare captures when a change has no visible effect.

## Verification
- Captures `out/map-visual/v3groundfinal-*.jpg` (8 views, same
  cameras), viewed. Static merge 1,887 meshes -> **11 draws**
  (+BakedLighting = 12 surfaces, budget <=14). Tris 76,484
  (test_opt_draw_cpu print, budget <80k).
- Tests: test_visual3_ground + test_texture_vram_imports +
  test_opt_draw_cpu: asserts 631/636; the 5 failures are GUT
  "Unexpected Errors" from missing imported audio/GLB resources
  in this sparse worktree during arena builds (pre-existing,
  also in baseline capture), not assertion failures. Texture
  caps 4/4, surfaces=12.
- Honest score vs reference: ground/shadow **6.5–7/10** (was
  ~4). Real worn asphalt, soft shadows, worn lines, soft
  stains read at eye height. Not 8/10: foreground still smooth
  at grazing angles (project aniso level 2 — coordinator call
  to raise to 4), tone still brown-grey vs reference grey, no
  puddle reflection layer. Whole-frame score also depends on
  other workers' grade/containers/backdrop.
