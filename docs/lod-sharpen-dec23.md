# Distance LOD + texture sharpening (lod-sharpen-dec23)

Branch `lod-sharpen-dec23` from main `79087a9`. Patrick's CODM
observation: far textures/assets blurry/boxy, close details
sharpen. Implemented as (1) real distance LOD for layout
containers inside the merged static map, (2) texture sharpening
so close reads sharp and far softens only by natural mip
selection, (3) the public-study matte container values
(`4e07660`, verified not in main: 0.45/0.35/0.34 -> 0.28/0.18/0.22).

All numbers headless census on this VM — **NOT device FPS**.
Reproduce: `godot --headless --path . res://tools/perf_lod_census.tscn`
(scene, not `-s`: ArenaNeon references the AudioManager autoload,
whose global does not resolve in SceneTree-script mode) and GUT
`test/test_lod_sharpen_dec23.gd`.

## Why the old system could not LOD

ArenaNeon static-merges ~2,250 meshes into ~11 map-spanning
tint-bake draws. Per-mesh `visibility_range` values set at build
time were discarded by the merge (merged draws explicitly
infinite), and the near/far container choice was static per
placement: layout containers always detailed (even across the
map), backdrop row A always far. MultiMesh (ArenaPvP) has the
same property per group: instances spread map-wide, one range
for all — ranges there stay structure-wide on purpose.

Probed on Godot 4.7.2 Compatibility: visibility-range distance is
camera to **AABB closest point**, not node origin (box with verts
baked 40 m from origin, `end=30`, hid; `begin=24` box at 40 m
showed). Chunked merged draws therefore work if each chunk's
verts/AABB are local to the chunk.

## Chunked container LOD pairs

Layout containers (`_add_container(detailed=true)`) now place
**both** variants (detailed near mesh incl. hardware, far mesh
hardware-stripped/floor-stripped; half containers gained a real
far variant — the old single `half` cache key meant far halves
did not exist), tagged `lod_role/lod_chunk/lod_centre`.
`_merge_static` folds each variant into a per-chunk draw
(16 m XZ cells, verts baked relative to chunk centre, node at
centre) instead of the map-spanning container draw. Every other
family keeps its one merged draw.

Ranges (`GraphicsAAA.apply_lod_pair_range`, fade-self both):
near `begin 0 / end 18 / end_margin 4`; far
`begin 14 / begin_margin 4 / end 0 (infinite)`. The 14–18 m
band crossfades (both submit, alpha-hash in Compatibility);
outside it exactly one variant per chunk submits. Far chunks
never cast shadows.

Census-tuned, not guessed:
- 30 m switch + backdrop pairing: submitting 124–157k tris —
  **worse than the 108,708 baseline** (nearly every chunk inside
  near range from centre; backdrop near upgrade ~44k tris for
  stack tops over the wall cap).
- Backdrop row A / crane load therefore stay far-only in the
  global container draw (same 1K texture/normal; only hardware
  and decimation differ).
- 8 m chunks: centre −4% more tris for +12 submitting draws —
  rejected.
- Final: 16 m chunks, 18 m switch, 4 m fade.

### Census (yard, map 1)

Baseline main: **11 draws / 108,708 tris** submitting everywhere.
Now: 27 stored draws / 117,015 stored tris (both variants;
8 LOD chunks, near 37,662 / far 8,307 container tris — far is
22% of near), submitting:

| camera | draws | tris | vs baseline |
|---|---|---|---|
| spawn_east | 19 | 96,390 | −11% |
| spawn_west | 20 | 92,465 | −15% |
| centre | 19 | 108,708 | 0% (all chunks near) |
| overview | 19 | 79,353 | −27% |

Draws +8–9 submitting is the cost; ~20 static draws is still
far inside a 2019-phone budget and frustum culling now works
per chunk (map-spanning draws never culled). Centre equals
baseline because every chunk AABB is within 18 m of centre —
the win is at spawns/edges/overview, i.e. most of a match.

Dry Dock (map 2): unchanged 12 draws / 70,314 tris. Its layout
containers are the CC0 barricade prop (single mesh, no far
variant exists) and backdrop containers are far-only as on the
yard. ArenaPvP unchanged (64 draw proxy, ranges 110/70/0).

## Texture sharpening audit

- **Mipmap bias was the close-blur**: `TEXTURE_MIPMAP_BIAS`
  [1.0, 0.5, 0] sampled a coarser mip at *every* distance on
  Low/Medium. Now [0.5, 0.0, −0.25]: Medium unbiased (close
  sharp, far mips down naturally — the CODM read), High a
  quarter-mip sharper, Low half a mip (bandwidth floor at 0.50
  render scale). Viewmodel bias stays 0.
- **Anisotropy was High-only**: Medium used plain linear
  mipmaps — the grazing-angle ground/container-side blur.
  `GraphicsAAA.apply_level` now sets anisotropic filtering
  Medium+; project cap is level 2 = **4x** (enum
  Disabled/2x/4x/8x/16x), Low stays linear.
- **project.godot parse bug**: an inline `#` comment on the
  occlusion line broke parsing — probe read
  `mesh_lod/lod_change/threshold_pixels` back as the 1.0 default,
  the intended 3.0 never applied. Comment moved to its own `;`
  line; test pins the parsed value.
- **.import audit**: every map/container/ground texture
  (`assets/textures/` + `polyhaven/`, 30+ files) already has
  `mipmaps/generate=true` + VRAM compression (ETC2/ASTC) at
  512/1024 caps; the colour LUT is the only no-mip exception, by
  design. No import change needed — pinned by test.
- Materials already used `LINEAR_WITH_MIPMAPS_ANISOTROPIC` at
  build; tiering in `apply_level` was overriding it off below
  High. Raw-file `_tex()` path generates mipmaps; exported pack
  uses the imported ETC2 chain.

## Capture

`tools/lod_sharpen_capture.tscn` (Medium tier): same east
container from spawn west (~38 m, far chunk + natural mip) and
door-close (~3 m, near chunk + anisotropy), plus grazing
ground. Composite delivered to Patrick separately; frames in
`out/lod-sharpen/` (untracked).

## Conflict-prone files (layout twin in parallel)

No layout positions touched. Touched: `scripts/arena_neon.gd`
(`_add_container`, `container_model_parts` key, `_merge_static`,
`_append_tinted` offset param, matte values),
`scripts/graphics_aaa.gd` (LOD constants/helpers, aniso tier),
`scripts/feel_adaptive_quality.gd` (bias table), `project.godot`
(rendering section), `tools/perf_lod_census.*`, draw-budget
assertions in 6 test files (stored vs submitting), new
`test/test_lod_sharpen_dec23.gd`, `tools/lod_sharpen_capture.*`.
