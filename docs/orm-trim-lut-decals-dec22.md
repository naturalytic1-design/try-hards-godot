# ORM trim sheets + LUT + detail decals (2026-12-22, aaa-orm-trim)

Patrick ordered AAA guidance implemented. This slice: packed ORM,
colour LUT, decals. Base c0d0dd4. Renderer: gl_compatibility
(Godot 4.7.2), captures llvmpipe (software GL) — no phone numbers.

## Already present at c0d0dd4 (not re-done)

- PBR triplanar materials from CC0 Poly Haven sets, but roughness
  was a lone texture fetch; no `ao_texture`, no `metallic_texture`,
  no packed ORM anywhere.
- Film grade = ACES + Environment adjustment (brightness/contrast/
  saturation). No `adjustment_color_correction` LUT.
- Bullet-hole impact decals: pooled oriented quads in
  `effects_manager.gd` (pool + blood pool), explicitly because
  Compatibility Decal support was untrusted. No static dirt/stain
  detail decals on the map; grounding was the baked shadow/AO
  merged mesh in `GraphicsAAA.add_static_gi`.
- Shared-material discipline already existed in embryo: steel
  tint-bake merge (one draw), cached `_steel_mat`, ground/cover/
  strip singletons in GraphicsAAA.

## Trim-sheet material set (the shared set, documented)

The map is boxes; triplanar world-scale UV is the trim sheet —
constant texel density with zero per-mesh UV authoring, and every
surface reuses one of a handful of shared materials, so the static
merge stays ~15 draws:

| Material | Set | Used for |
|---|---|---|
| ground (`arena_neon._ground_mat`) | road_damaged + detail | arena floor |
| steel family (`_steel_mat`, tint-baked to 1 draw) | container | containers, barriers, tunnel, crane/fence steel |
| concrete (`_concrete_mat` family) | concrete | walls/blocks |
| diamond plate (`_diamond_mat`) | diamond | Dry Dock platform |
| crate (`_crate_mats`) | planks | crates |
| cover/ground singletons (GraphicsAAA) | container/asphalt | loaded-map restyle path |
| strip (emissive, tamed) | — | emissive strips |

Rule: a new surface picks a row and a tint; it does not get a new
material. Tints bake into vertex colour at merge time.

## Packed ORM

`tools/make_orm_textures.py` (committed, re-runnable) packs
`<set>_orm_512.png` for asphalt/container/concrete/diamond/planks/
road_damaged from the in-repo Poly Haven sources:

- R = derived cavity AO (normal-slope + blurred albedo crevice,
  wrap-blurred, mean-normalised 0.92). Honest label: micro-AO
  derived from the maps, NOT a geometry bake. Geometry AO remains
  the baked contact-shadow mesh + High SSAO.
- G = the set's existing roughness map, unchanged; the material
  roughness scalar still multiplies it, so the graded look holds.
- B = metallic mask (wear from roughness, 0.3–1.0; 0 for
  dielectric sets). Material metallic scalar stays authoritative.

`GraphicsAAA.apply_orm(mat, set_name)` wires ao/roughness/metallic
textures + channels (R/G/B) to the one packed texture, falling back
to the lone roughness jpg if no ORM exists. Both `_pbr`
(graphics_aaa) and `_pbr_mat` (arena_neon) route through it, plus
the arena ground material. One triplanar fetch (3 samples) now
returns AO+roughness+metallic where it returned roughness alone —
same sample count, two extra maps.

Tier registry (`register_pbr_material`/`apply_level`): Low =
albedo only (ORM dropped with normal), Medium = +normal,
High = +ORM. Anisotropy High only, as before.

## Colour LUT — empirical Compatibility probe (PROVEN, wired)

`tools/aaa_lut_decal_probe.tscn` renders an unshaded wall under
extreme channel-swap LUTs in every plausible format plus identity
diagnostics and a red Decal node, sampling the centre pixel each
time (llvmpipe, gl_compatibility, Godot 4.7.2). Measured:

- No LUT: in (0.45, 0.55, 0.65) → (0.451, 0.553, 0.651).
- **256×1 identity ramp → input returned** (also GradientTexture1D
  identity). `adjustment_color_correction` IS honoured in
  Compatibility, as a **per-channel 1D LUT**.
- 3D LUT strips scramble: identity 1024×32 strip →
  (0.455, **0.0**, 0.643); channel-swap strips likewise zero the
  green channel. A Unity-style 3D strip must NOT be shipped here.
- **Decal node: opaque red Decal over the wall changed nothing**
  (centre pixel identical visible vs hidden). Decal nodes do not
  render in Compatibility in 4.7.2 — merged-quad decals are the
  only path, which is what this slice builds.

So `tools/make_warm_film_lut.py` writes `warm_film_lut.png` as a
256×1 per-channel strip: R/G/B curves are the film transform of a
grey ramp (teal shadows: B≥R low; warm highlights: R>B high;
gentle S-curve; warm-black lift). Sample points: in 32→(33,34,34),
128→(133,133,132), 192→(202,199,195), 255→(255,255,248).
`make_world_environment` binds it when the asset loads; the
adjustment grade remains underneath and is the fallback.

## Detail decals — one merged mesh, no per-decal nodes

Static dirt/stain/bullet-pock detail is ONE merged mesh
(`DetailDecals`, built in `add_static_gi` from the same block
table as the baked shadows): wall-base grime streaks, ground
stains at block feet, and deterministic bullet-pock clusters on
tall solid faces. One 256px code-generated atlas (stain blob /
streak gradient / pock cluster), one material, one draw call,
all tiers (it is the grounding Low cannot get from SSAO).
Dynamic bullet holes stay the existing pooled quads.

## Captures + honest score (llvmpipe, High tier, same cameras)

`tools/aaa_orm_capture.tscn -- before|after [wide|close]`
(before = c0d0dd4 scripts stashed, identical scene build):
`out/aaa-orm/{before,after}-{wide,close}.png`, viewed by the
author. Pixel diff: wide mean |Δ| 1.45/255, 1.5% of pixels move
>8 — at arena distance this slice is nearly invisible, as
expected for micro-AO + split-tone. Close (container wall base):
mean |Δ| 3.48, 24.2% of pixels >8 — grime streaks at container
feet, ground stains, pock clusters and warmer highlights read
clearly; bases no longer meet clean ground with a hard line.
The big ground sun-glare blowout in the close frame is identical
before/after (pre-existing, not this slice). Honest score for
the slice: close framing ~6.5→7/10, wide unchanged ~6.5/10.
ORM/LUT/decals are grounding polish, not the AAA jump by
themselves; no phone run, llvmpipe only.

Tests: new GUT `test/test_orm_lut_decals.gd` 7/7 tests, 59
asserts; existing `test/test_graphics_aaa.gd` 15/15 PASS.
