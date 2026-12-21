# Visual redo C — perimeter, backdrop, prop density (2026-12-21)

Scope: `scripts/arena_neon.gd` functions `_add_perimeter`,
`_add_skyline`, `_perimeter_detail`, `_wall_signs`, plus new
`_add_backdrop` / `_add_props` (one added call in `build()`).
Layout, collision, spawns, sightlines, ground, tints, signage and
lighting are untouched. No dynamic shadow map (baked sun stands);
grounding is contact-shadow quads + grime plinths.

## Perimeter

- Wall tint is blue-weighted (`0.52, 0.60, 0.78`) to cancel the warm
  concrete albedo (avg 141,133,112), landing at neutral weathered
  grey in frame instead of tan.
- `_perimeter_detail`: light-grey cap + dark coping, panel pilasters
  every 4 m and a horizontal seam on **both** faces (overview sees
  the outer face), dark grime plinth at the base inside and out,
  corner pillars with caps, oil streaks above the plinth.
- Fence: posts every 2.8 m, three rails, vertical wires every
  1.4 m in desaturated (galvanised) steel — chain-link read at yard
  distance without a transparent texture or a new material.
- Wall signs shrunk to painted-wall scale (SECTOR 3.8 m, others
  1.1–1.9 m) on a consistent datum between pilaster bays.

## Backdrop (`_add_backdrop`, both maps)

Replaces the old scattered skyline rows (random gaps at ±30–41 m,
floating on a pale apron) with an aligned port ring:

- Dark concrete apron overlay beyond the walls with worn lane
  dashes and expansion joints in the stack aisles.
- Container rows tight behind every wall on a 6.3 m bay grid:
  row A 2–3 high (north/south use the corrugated container mesh,
  east/west plain steel boxes for tri headroom), row B 2–3 high,
  row C segments leaving the centre open for warehouse/crane,
  corner stacks closing the ring. Deterministic grey-led tint
  pattern (grey/rust/blue, green rare, no teal/orange).
- Two original gantry cranes from merged boxes/beams: X-braced legs,
  portal beams, truss boom toward the yard, A-frame + tie rods,
  machinery house, trolley/cab/cables/spreader; the NW crane carries
  a suspended container. Clean-room geometry, existing steel family.
- Four warehouse blocks (pitched steel roofs, roller doors with
  lintels, window strips, parapets, plinths) and distant port
  blocks for horizon depth; four 12 m light masts outside corners.
- Everything outside the walls, no collision, cast-shadow OFF to
  merge into the existing skyline draw groups.

## Prop density (`_add_props`, container yard only)

34 visual-only clusters (17 spots × 180° rotational mirror):
crate stacks with posts/rails, banded steel drums, pallet +
tarp-covered stacks, sandbag pyramids, concrete block stacks.
All hug walls or container faces in dead pockets, depth ≤0.95 m,
clear of lanes, connectors, spawn doors and spawn points; no
collision, no footprint, no navmesh change. Cast-shadow ON so they
merge with the layout-cover groups; contact quad under each cluster.

## Budgets (measured in this tree, Iron Rift GLBs not imported)

- Static merge: 1,796 meshes → **11 draws** (baseline 482 → 11;
  zero new material/shadow-flag groups, so the full-import count
  moves by the same zero).
- `test_bo6_map_dec21`: 12 merged meshes (incl. baked GI), 63,332
  tris (budget ≤14 draws, <80k tris); 6/6 pass.
- `test_map2_dry_dock`: 14 merged meshes, 62,004 tris (budget 16);
  12/12 pass. `test_arena_neon`: 11/11 pass.
- Captures: `out/map-visual/c{0-base,1,2}-*.jpg` (two iterations
  viewed; iteration 2 cooled the greys, galvanised the crane/fence
  steel, darkened stack roofs, muted backdrop tints, and moved
  east/west row A to plain boxes for tri headroom).
