# Visual3 Dry Dock — CC0 asset pivot (2026-12-21, Patrick)

Patrick: "assets problem... use real CC0 AAA props/containers/
warehouse assets sourced licence-verified, replace boxy procedural,
design ref first, render, 8/10, mobile budgets."

## Design reference (mechanisms/look, clean-room)

CODM/BO6 small-map dressing standard: cover objects are modelled
things with silhouettes — corrugated container with door hardware,
jersey barrier with the real stepped profile, ribbed fuel drums,
sealed supply crates with lids/latches, generator/cable-reel/
sandbag dressing in dead pockets — not textured boxes. Muted
palette, no yellow, signage decals on container sides, backdrop
warehouses/cranes fill the horizon. Same layout/collision/spawns/
sightlines as the Dry Dock design doc; only the visuals of cover
and dressing change.

## Sourced assets (licence-verified, already in repo)

**Zombie Quarantine Streets** by 3DAssets.dev — **CC0 1.0**
(`assets/props/zombie-quarantine-streets/README.md`, CREDITS.md;
converted copies, geometry untouched). Probed in-engine
(`tools/cc0_probe.gd`): shipping-container barricade
6.11×2.5×2.6 m/216 tris, sealed supply crate 1.0×0.85×0.75/48,
fuel-drum pair 1.44×0.94×0.61/320, concrete jersey barrier
3.0×1.05×0.9/72, diesel generator 1.8×1.8×1.0/96, cable reel
1.4×0.8×1.33/120, sandbag wall 2.98×0.75×0.45/144, guard booth
2.3×2.9×2.3/132, searchlight tower 2.0×5.6×2.0/132, stacked road
plates 2.18×0.32×1.5/48. The pack is flat-colour low-poly with a
shared 7-colour palette and no textures — on its own that reads
toy-like, so palette roles are remapped onto the map's existing
CC0 Poly Haven PBR families (container steel / concrete / planks,
tint-bake groups): modelled silhouette + photographic material,
and zero new merged draws.

Rejected: Kenney barrel/crate (textured but tiny/toy scale, pack
mixing), Iron Rift sandbags/jersey (2.6–2.8k tris each, licence is
assets-only banked — not wired), KayKit buildings (stylised town
look, wrong for a dock).

## Plan (Dry Dock only; map 1 untouched)

- `container` → GLB container scaled to the layout box (full and
  half lengths), primary palette role = layout tint (base identity
  kept), accent roles = brown-grey/grey-green steel.
- `crate` → sealed supply crate scaled to box, planks primary.
- `barrel` → fuel-drum pair scaled to footprint, brown-grey/slate.
- `barrier` → jersey barrier scaled to box, stained concrete.
- Dressing (visual only, mirrored pairs, dead pockets): generators
  in the hall, cable reels in the alley, sandbag walls on the
  apron, road plates at the bases, guard booths + searchlight
  towers outside the walls in the backdrop ring.
- GLTF load pattern copied from `arena_pvp.gd` (PackedScene first
  for exported packs, raw GLB fallback, static template cache);
  procedural visual remains the fallback if a GLB fails.
- Budgets: ≤16 merged draws (remap into existing tint-bake
  families), <80k tris (GLB cover is lighter than the procedural
  container mesh it replaces), no new textures, no yellow.
- Verify: all 7 map2 cameras rendered + viewed, map1 regression
  capture, `test_map2_dry_dock` (draw/tri budget, no yellow).

## Measured results (2026-12-21, built + iterated)

- All Dry Dock container/crate/barrel/barrier cover is now the CC0
  models above; dressing pairs + booths/towers placed. Layout,
  collision, spawns, sightlines untouched (visual swap only).
- Static merge: 2,265 meshes -> 13 draws (this tree; Iron Rift
  GLB dressing not imported here, so full-import count needs the
  coordinator re-measure — remap adds no material family, so the
  delta vs the 14-draw backdrop measure should hold).
- `test_map2_dry_dock`: 12/12 pass, merged 14 meshes incl. baked
  GI, 51,914 tris (budget 16 / <80k), no yellow.
- Renders `out/map2/cc0final-*.jpg` (all 7 cameras, viewed) +
  `v3base-*` before + `cc0map1-*` map-1 regression (unchanged,
  11 draws). Iterations: cc0a every prop olive (palette role
  misread), cc0b identical (exact colour match never fired —
  nearest-palette matching fixed it), cc0c correct roles.
- Honest score: 7.5/10 eye-level (hall 8, overview 8, alley 7).
  Modelled cover reads real now (ribbed drums, jersey profile,
  lidded crates, container hardware); remaining gaps are the
  pre-existing ones — alley south wall flat blue-grey, baked-GI
  ground chevrons, roof-deck streak glare, red KEEP CLEAR accent
  signs, tint-2 containers still the most olive surface. Not
  claimed 8/10 overall.
