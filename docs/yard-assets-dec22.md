# Yard assets integration (2026-12-22)

Sourced set integrated into `scripts/arena_neon.gd` on branch
`yard-assets-dec22` (generator `tools/build_yard_assets.py`,
licences in CREDITS.md/SOURCES.md):

- Map 1 layout: Lucian slat crates (atlas), CC0 ribbed drums
  (extended from Dry Dock). Authored jersey-profile barriers kept
  (Poly Haven blocks were rectangular and 2k tris each after
  decimation; the authored profile + weathered concrete reads
  closer to the reference for ~200 tris).
- Edge props (rotational pairs): Poly Haven blue/red drums,
  cement sacks, tyre+trashbag debris, James White pallet under
  the CC0 supply crate. All atlas props merge to one draw.
- Structures: 3DAssets gantry crane (NW, portal axis to yard),
  floodlight masts (NW/SE corners), staging towers (NE/SW),
  scaffold runs (west/east walls), procedural watchtower pair
  (N/S skyline), warehouse walls re-clad corrugated. Flat source
  colours remapped to existing PBR families (+0 draws).
- Sky: Kloofendal Overcast pure-sky EXR + shader retune to pale
  overcast (photo sun patch yawed onto the arena sun, painted
  glow cut to avoid double glow); fog/ambient pulled back.
  Container liveries/grade saturation untouched (richness stays
  in the boxes, per Patrick's too-dull call).
- Budget: Iron Rift sandbag/jersey dressing retired
  (-5,412 tris, -2 draws) and procedural corner masts retired.
  Map 1: 106,186 tris/12 meshes -> ~108k/11 (measured census,
  test_prop_density.gd ceilings updated). Dry Dock likewise
  down. No layout/collision/navmesh/sightline change.
