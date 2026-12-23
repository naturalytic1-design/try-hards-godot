# CC0 4K masters integration (2026-12-23)

Priority derivatives only; 4K/8K masters stay in
`~/workspace/cc0-4k-masters/` out of repo/APK. Bakes:
`tools/make_cc0_4k_derivatives.py` (textures + 4x4 yard atlas),
`tools/build_cc0_4k_props.py` (Blender decimation). Shipped
tiers resolve per graphics level via TextureTiers; `*_2k.jpg`
is export-excluded, so phones get 1K/512/256.

## Wired (visible in centre_lane/overview)
- Corrugated Iron 02 luminance skin replaces Container Side
  512 on the whole steel_desat family (cladding/tunnel/crane/
  frames), 1K/512 diff, true 2.7 m tile.
- Factory Wall ribbed cladding on warehouse walls (92% desat
  after renders read mint), Painted Metal Shutter on roller
  doors, Box Profile luminance on warehouse/hall roofs (old
  rusty steel family retired; poles/ladders -> steel_desat).
  Net +2 merged draws (factory + shutter).
- Weathered Brown Planks on crates/pallets (1K/512).
- Hangar Concrete Floor stain derivative blended 45% with the
  shipped weathered concrete on barriers/perimeter (pure
  hangar rendered flat blue-grey), hero 2K/1K/512.
- Asphalt 02 multiply-grain + normal as ground detail layer
  (512/256), replacing Meshy detail.
- Yard atlas rebuilt 4x4 tiered 2K/1K/512 from 4K diffuses;
  old props re-decimated/re-UV'd, slat-crate tile desaturated
  (was saturated orange). New props, all rotational pairs:
  portable generator 26,419->698 tris (replaces 96-tri CC0
  generator, map 1), jerrycan 20,022->350 at drum clusters,
  wooden military crate 22,986->499 north wall, concrete road
  barrier 02 23,822->550 replacing procedural blocks, propane
  tank 5,238->320 at cement sacks. Barrel/tyre/cement already
  in game, re-baked from 4K masters. Decimation is the LOD
  (merged static props have no per-prop distance LOD).
- Sky: Overcast Soil Pure Sky 1K EXR derivative of the 8K
  master replaces Kloofendal Overcast after same-camera
  centre_lane comparison: real cloud deck vs flat pale blue;
  mean saturation 0.184 vs 0.191, sky RGB 181/183/190 vs
  173/181/193 (neutral grey, not dull in frame).
- Green Metal Rust evaluated, not wired as a surface (flat,
  dark; factory wall covers green cladding better) — banked
  as an atlas swatch tile with planks/corrugated.

## Budget (measured)
- Map 1 stored: 110,322 -> 114,916 tris (<115k), meshes
  27 -> 29 stored (LOD chunk pairs; ~21 submitting).
  Dry Dock 69,650 tris, meshes 14. Caps updated in
  test_prop_density.gd with the +2 cladding draws named.
- APK: new shipped texture tiers ETC2 ~5.6 MB gross, offset
  ~3.5 MB by export-excluding superseded concrete_weathered /
  meshy_ground_detail / container_livery / container_side /
  planks / Kloofendal skies; net ~+2 MB + 137 KB new GLBs.
- Tests: texture_tiers 4/4, prop_density 2/2, texture_vram
  6/7 (cap test fails only on pre-existing hero-tier files:
  concrete_weathered/ground_wet/meshy/road_damaged 1K/2K,
  unchanged from main; cc0 files pass).

## Verification
xvfb llvmpipe map_visual_capture centre_lane before (3ee72e8)
vs after, same camera, viewed: warehouse ribbed cladding +
dark window band, shutter doors in overview, dark wood slat
crates (first after-render caught stale imported GLB cache
sampling the new atlas red/white — regenerated props must
reimport; capture used raw-GLB fallback), jerrycan/military
crate/barrels visible right, ground crack detail stronger,
cloud-deck sky. Honest ~7.5/10: perimeter wall still smooth
blue-grey panels, factory cladding keeps a green-grey cast,
generator/barrier placements are edge-of-frame in centre_lane
(visible in overview/spawn views), no phone/APK test.
