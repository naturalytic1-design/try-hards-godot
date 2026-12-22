# AAA perf slice: LOD ranges, MultiMesh, pooling, render scale, ETC2 audit

Branch `aaa-perf-lod-pool` from main `c0d0dd4`, 2026-12-22.
All numbers headless census on this VM — **NOT device FPS**.
Reproduce: `godot --headless --path . -s tools/perf_lod_census.gd`
and GUT `test/test_aaa_perf_lod_pool.gd`.

## Confirmed already present (not rebuilt)

- Render scales `feel_adaptive_quality.gd`: world 0.50/0.70/1.0,
  viewmodel 1.0/1.0/1.0 (Mali black-screen path), bilinear only.
- ETC2/ASTC: `textures/vram_compression/import_etc2_astc=true`.
- `tracer_pool.gd` pooled; ArenaPvP already had 10 MultiMesh groups.
- Effects pooling was already complete: muzzle flash (world pool 4
  + viewmodel pool), hit spark 6, hit flash 8, casings 16, blood
  decals 32, impact decals 24, death/smoke/cloud/burst/footstep/
  arc/projectile pools. Zero `instantiate()`/`queue_free` in
  `effects_manager.gd`. One genuine gap fixed: flash Sparks/Smoke
  CPUParticles were the only pooled particles with
  `cast_shadow=ON`, and flash expiry left `emitting=true` on the
  pooled node. Both fixed; `test_effects_pool_rendering.gd` went
  from 2 failing tests to green.

## (1) Size-based visibility ranges

Was: flat 95 m in `GraphicsAAA.apply_arena_materials` (no caller),
flat 120 m in ArenaNeon `_mesh_instance`, flat 95 m with **no fade
mode** (hard pop) in IronRiftDressing, infinite everywhere in
ArenaPvP. None of those culled anything inside 56–85 m-diagonal maps.

Now `GraphicsAAA.visibility_range_for_size(size, solid)` by AABB
diagonal, all with fade margins + `VISIBILITY_RANGE_FADE_SELF`:

| class | diag | end | margin |
|---|---|---|---|
| small dressing | <3 m | 40 m | 6 m |
| small solid cover | <3 m | 50 m | 6 m |
| medium | <7 m | 70 m | 8 m |
| structure | ≥7 m | 110 m | 12 m |

Small solid uses the top of the 30–50 m guidance: cover must not
vanish while its collision still blocks shots. Applied in
`apply_arena_materials`, ArenaNeon `_mesh_instance`, IronRift
dressing, and every unbatched ArenaPvP builder (boxes, cylinders,
platform slab, ramps, GLTF singles, GLTF visual).

Honest limits: ArenaNeon (the played map) static-merges victims
into ~10 map-spanning draws; a per-mesh range cannot cull a merged
draw (origin/AABB spans the map), so merged draws are explicitly
infinite. Same for MultiMesh groups in ArenaPvP (instances spread
map-wide; a small range would fade near instances with far ones) —
they take the structure range, clouds infinite. Batching trades
per-instance culling for one draw; for 12–256-tri props on a
CPU-bound phone that is the right trade. Net effect today: ranges
bite on ArenaPvP's unbatched medium GLTF props (70 m: gate, booth,
tower, car, crossing) and any future unmerged dressing; the played
map's win remains its ~10 merged draws.

## (2) MultiMesh batching (ArenaPvP, the unmerged map)

Before: 77 MeshInstance3D + 10 MultiMesh (34 instances),
draw proxy (surfaces + groups) **87**, tris 17,521, all ranges 0.
After: 34 MeshInstance3D + 30 MultiMesh (77 instances),
draw proxy **64 (−23, −26%)**, tris **17,521 (identical)**,
ranges {110: 51, 70: 12, 0: 1 cloud group}.

Newly batched: barriers 6→2 groups, crates 9→8 (exact size+tint;
wood UV is size-dependent), barrels 6→2 (per tint, new
`_add_merged_cylinder`), bunkers 2→1, fort blocks 2→1, road
strips 4→2, clouds 6→1 (unit box, per-instance scale), repeated
GLTF props sandbag ×4 → 1 group and jersey ×2×2 meshes → 2 groups
(deferred `_flush_gltf_batches`; single placements keep their own
instance + range; multi-surface templates fall back to singles).
Collision bodies, shapes and footprints are created exactly as
before — only visuals move. ArenaPvP layout tests (sightlines,
walkability, footprints) pass unchanged.

## (3) Pooling

See "already present" above. New GUT test fires 20 rounds of
muzzle/spark (plain+flesh)/casing/blood/impact and asserts zero
node allocation, plus source-greps for instantiate/queue_free.
Grenades remain per-throw RigidBodies (low frequency, net-tracked;
pooling them is a gameplay-risk change, not done).

## (4) Texture import audit (.import, scripted)

246 texture imports tree-wide: 126 VRAM-compressed mode=2
(66.8 MB source, 99.5% of bytes, all with mipmaps), 120 lossless
(0.3 MB): 100 UI icons, 13 GUT addon images, 5 palette/atlas prop
textures (documented ETC2-bleed exception, largest 19 KB), icon,
splash. Zero textures without an `.import`. **No import settings
needed fixing.** One test bug found: `ground_asphalt_diff_1k`
(1024, ground-dec22 screen-filling albedo) lacked the documented
cap exception its road sibling has, failing
`test_texture_import_caps` on c0d0dd4 — exception added with
rationale, texture unchanged. New full-tree audit test pins:
mode=2 ⇒ mipmaps, lossless only under ui/props.

## (5) Render scale vs 0.65–0.75 guidance

Medium 0.70 is inside the guidance. Low 0.50 is deliberately
below: it is the 2019-phone floor, and 0.65 costs +69% pixels
(0.65²/0.50²) with no device evidence it holds frame rate.
High 1.0 native. Adaptive quality already steps tiers on frame
time. **No change** — evidence does not support raising Low.

## Tests

31/31 GUT pass: `test_aaa_perf_lod_pool` (5, new),
`test_texture_vram_imports` (4), `test_effects_pool_rendering`
(10, was 2 failing), `test_arena_pvp` (12). Headless dummy
renderer; ArenaNeon build headless hits a pre-existing
`reverb_bus_enable` script error in `_add_reverb_zones` (not this
slice) so its merged-draw count stays covered by
`test_opt_draw_cpu.gd`. No APK, no device numbers claimed.
