# Texture import caps per tier (texture-caps-dec21, 2026-12-21)

Scope: audit shipped texture sizes + ETC2 state, implement import
`process/size_limit` caps, measure memory/draws before/after.
No animation/FPV-pose/netcode touched, no APK built.

## Audit (main @ 4375564)

130 shipped standalone textures (export excludes + `.gdignore`
banked sets removed): 85×1024², 28×512², 3×2048² (character,
already `size_limit=1024`), loading_bg 1600×900, rest small UI/icons.
110 already VRAM-compressed ETC2 (opt-renderer-texture), mipmaps on.
GLB embedded images extract to these standalone files
(`gltf/embedded_image_handling=1`), so standalone caps are the
runtime caps; verified by loading mega-ar/ak74u GLBs and reading
material texture paths. All-resident GPU estimate before: ~107.8 MB
(ETC2 RGB 0.5 B/px, RGBA/normal 1 B/px, mips ×4/3; lossless at
3–4 B/px). Boot preloads all 17 guns, so most of this is resident
in a match on high-RAM devices; low-RAM preload diet skips some.

Findings that cost real memory:

- 16 FPV roughness/AO maps at 1024² (14 `bake_rough` + 2 mp5a5 AO):
  10.67 MB for low-frequency data on black guns.
- KayKit `citybits_texture.png` 1024² lossless+mips: 5.33 MB
  (palette texture, kept lossless, just oversized).
- `loading_bg.jpg` 1600×900 lossless, **no mipmaps**: 4.12 MB RGB8
  for a loading-screen photo.
- Everything else was uncapped (`size_limit=0`): correct today,
  one 2048 source away from 4× a gun's VRAM tomorrow.

## Caps implemented (113 `.import` files)

One cap ships in the APK; tiers sample down from it via the existing
`FeelAdaptiveQuality.TEXTURE_MIPMAP_BIAS` (world Low +1.0 = half
res, Med +0.5, High 0; viewmodel bias 0 at every tier).

| Category | Cap | Effective Low/Med/High | Change |
|---|---|---|---|
| FPV albedo/normal (weapons/viewmodel) | 1024 | 1024/1024/1024 (VM bias 0) | enforce |
| FPV roughness/AO | 512 | 512/512/512 | **cut 1024→512** |
| Character (2048 sources) | 1024 | 512/~724/1024 | already |
| World textures, iron-rift models | 512 | 256/~362/512 | enforce |
| Props palette (lossless) | 512 | 256/~362/512 | **kaykit cut**, rest enforce |
| Sky EXR | 1024 | — | enforce |
| loading_bg | 1280 ETC2+mips | — | **was lossless 1600×900** |

All-resident estimate after: ~91.3 MB (**−16.5 MB, −15%**):
rough/AO 10.67→2.67, kaykit 5.33→1.33, loading_bg 4.12→0.59.
Per-gun resident (equipped FPV set): mega-ar 2.67→2.17 MB;
AK74U/CAR-15 extracted sets unchanged at 12.0 MB (unnamed
`Image_N` maps, cannot tell rough from albedo — left at 1024;
naming them would unlock ~1 MB/gun).

Gate: `test/test_texture_vram_imports.gd::test_texture_import_caps`
fails on `size_limit=0` or over-cap in any capped category.
`tools/perf_frame_bench.gd` now also reports texture/buffer/video
memory monitors.

## Measured before/after (llvmpipe, NOT a phone)

Method: `tools/perf_frame_bench.tscn`, xvfb + Mesa llvmpipe
(software GL, shared VM CPU), 640×360, graphics=1 (Medium),
4 bots, warmup 8 s + sample 10 s wall clock. Desktop loads S3TC
variants (verified DXT1/RGTC via `texture_2d_get`); ETC2 on
Android is the same bytes/px class, so deltas transfer, absolutes
do not. Frame times under llvmpipe are ~seconds/frame with the
swarm loading the VM — not quoted as performance, only draw calls
and resident texture memory are compared.

MEASUREMENTS-PENDING

Draw calls are not expected to move (caps change texture size,
not scene structure); any delta is bot/menu state noise.

## Not done / risks

- No phone verification: roughness at 512 and ETC2 loading_bg need
  a screenshot pass on Patrick's phone after the next APK.
- AK74U/CAR-15/colt/madson/mp5a5 unnamed maps stay 1024 (above).
- Resident texture memory in the bench (~640 MB monitor reading)
  far exceeds the 107.8 MB standalone estimate — the monitor
  counts render targets/sky radiance/font atlases and every
  preloaded gun; absolutes are editor/llvmpipe accounting, use
  the delta + ctex accounting, not the absolute, for phone math.
