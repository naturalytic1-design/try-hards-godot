# Visual depth — AO contact, layered skyline, ground depth (2026-12-22)

Base d9388ae. Baseline measured (opt_draw_audit, this tree):
114,546 tris / 14 surfaces (13 merged + BakedLighting).
After: 114,538 tris / 13 surfaces. Budget <115k / <=14 held,
one draw returned. No layout/collision/spawn/navmesh/UI change.
Both maps share the backdrop/ground code (Dry Dock included).

## AO contact depth
- Baked seam (GraphicsAAA.add_static_gi): tight directional seam
  (0.66 sun-opposite, fading by 0.68 m) replaces the 0.44 wash
  to 1.05 m; cast-shadow core 0.50->0.46, penumbra 0.85-1.55 m
  -> 0.58-1.02 m. Darkest alpha is now AT the contact line.
- Container vertex AO baked into shared near/far parts (base
  rail 0.52, roof rim, end frames): layout, stacked seams and
  backdrop row A ground for zero tris/draws.
- Backdrop/prop contact shadows: hard uniform-alpha rectangles
  -> soft ring quads (inner rect = footprint, alpha 0.88->0),
  folded into the paint tint-bake draw (-1 draw).
- Plain backdrop stacks/warehouses/far blocks: AO boxes
  (dark base band -> lit top, 18 tris, no underside).
- Removed the broad under-container dirt wash: it stacked with
  hull+seam into one fog blob (~1.6k tris back).

## Skyline layered backdrop (no void)
- Apron: pale concrete plane -> dark cool asphalt grid (yard
  ground draw) with large-scale variation + radial haze melt.
- Layer 2: staggered intermediate stack bays between row C and
  warehouses (N/S/E/W), offset half a bay for parallax.
- Layer 4 (52-85 m): segmented far stack walls with seam rhythm
  on all four sides, berthed ship north (hull/deck stacks/
  bridge/funnel), three far crane silhouettes. Fog hazes them.
- Warehouses/far blocks cooler+darker (aerial value steps),
  far blocks gain contact shadows + AO.

## Ground depth
- Variation field amplitude up + connector traffic polish;
  wall-base edge AO baked into floor grid; denser asphalt tile
  (2.3 m) + aggregate detail (0.85 m); cooler ground albedo.
- Tyre-track pairs running the lanes, dark concrete repair
  slabs with real edges (parallax), tar blobs softened.

## Diet (paid for the layers)
Under-box wash removal, grime blooms 36->20 pairs, crack chains
16->10 (tyre tracks replace), warehouse slats/mullions, tire
torus segments, barrel band/drum segments, sandbag top row,
fence post/wire spacing, AO-box undersides, apron cell size.

## Verification
- Captures depth-before/depth-after/depth-final (overview,
  centre_lane, spawn_east, flank_north, wall_north,
  tunnel_mouth), viewed each round; slab patches re-tinted
  after reading as pale sheets, far-crane booms shortened.
- Tests (headless GUT, this sparse tree): test_visual_depth_dec22
  + test_bo6_map_dec21: 9/10 tests, 353/354 asserts — the one
  failure is GUT Unexpected Errors from missing imported GLBs
  in the fresh worktree (pre-existing, same in baseline builds),
  not an assertion. test_visual3_ground + test_prop_density:
  3/5 tests, 129/131 asserts, same Unexpected-Errors cause;
  Dry Dock measured 14 meshes / 69,799 tris (budget 16 / 80k).
  A combined 4-file run OOM-killed in test_arena_neon (VM
  memory), so tests ran in chunks.
- Honest score: depth/grounding 6.5/10 (was ~5). Containers
  and props now sit in the ground, horizon has 4 readable
  layers, no pale void. Not 8: foreground asphalt still smooth
  at grazing angle, perimeter wall still tan-flat, backdrop
  row-A far containers still read skeletal over the wall,
  ship only peeks over the north sheds.
