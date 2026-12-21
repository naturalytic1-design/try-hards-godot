# Renderer + texture audit (opt-renderer-texture, 2026-12-21)

Scope: renderer choice vs the low-end 2019 phone floor, ETC2/ASTC import
state by category, DDS sources. No animation/FPV/netcode touched, no APK.

## Renderer: Compatibility confirmed, do not switch

- `project.godot`: `renderer/rendering_method` and `.mobile` are both
  `gl_compatibility` (OpenGL ES 3.0). Already pinned by
  `test/test_launch_renderer.gd` after the BUILD 8 S9+ launch crash:
  Forward+/Mobile are Vulkan-only, need Android 9+, and a Vulkan-init
  crash on a 2018/2019 driver cannot fall back to OpenGL.
- The Mobile renderer would buy clustered lighting at the cost of the
  floor devices. Compatibility is the correct renderer for this floor.
- Export preset is ARM64-only, min SDK 26 — noted, not changed here
  (32-bit 2019 devices are excluded by that, separate decision).
- `config/features` still carries the `"Mobile"` tag. Headless
  `--import` (Godot 4.7.2) does not rewrite it and the rendering-method
  settings govern; left alone rather than churn export feature tags.

## Texture import state before this branch

217 texture `.import` files total; 110 are `out/` evidence (export
excluded), 13 are GUT addon (export excluded). Of the 94 shipped:

| Category | Count | compress/mode before | Verdict |
|---|---|---|---|
| assets/textures (map) | 20 | 2 VRAM | already ETC2 |
| assets/sky (EXR) | 1 | 2 VRAM | already ASTC/BPTC |
| assets/weapons | 26 | 0 lossless | **fixed → 2** |
| assets/viewmodel | 16 | 0 lossless | **fixed → 2** |
| assets/characters | 6 | 0 lossless | **fixed → 2** |
| assets/props (palette) | 5 | 0 lossless | kept lossless (below) |
| assets/ui + icon/splash | 19 | 0 lossless | kept lossless (2D) |

`textures/vram_compression/import_etc2_astc=true` was already on, and the
export preset already has `vram_texture_compression/for_mobile=true`
(and for_desktop). The pipeline was enabled; the gun/body textures
simply never opted in. `compress/high_quality=false` everywhere, so
Android gets ETC2 (guaranteed by GLES3) rather than ASTC (optional on
old Mali) — right call for the floor; ASTC high-quality is a possible
later quality tier, at larger APK size.

Cost of the bug: weapons+viewmodel+characters are 48 textures, almost
all 1024² (characters 2048² capped by `size_limit=1024`). Lossless =
189 MiB RGBA base, ~252 MiB with mipmaps if all resident; one gun alone
(CAR-15, 12 textures) was ~64 MiB with mipmaps. ETC2 cuts that ~4x
(probe below: 1.33 MiB per 1024²+mips vs 5.33 MiB RGBA).

## Fixes on this branch

- 48 `.import` files (weapons 26, viewmodel 16, characters 6):
  `compress/mode 0 → 2`, remap rewritten to the `path.s3tc`/`path.etc2`
  variant form with `imported_formats`/`vram_texture` metadata —
  byte-identical to what Godot 4.7.2 `--import` writes (verified).
- 15 of those are normal maps (channel stats R≈127 G≈128 B≈245+,
  listed in the commit): `compress/normal_map 0 → 1` so ETC2 uses the
  two-channel normal encoding instead of treating them as colour.
- KayKit `citybits_texture.png` was the only 3D texture with
  `mipmaps/generate=false` → `true`. It and the Kenney palette
  colormaps stay lossless: ETC2 artifacts bleed across palette cells
  and the whole set is ~8 MiB.
- UI icons/loading background, icon, splash stay lossless (2D, alpha).
- New gate: `test/test_texture_vram_imports.gd` fails if a 3D texture
  regresses to lossless, loses mipmaps, ETC2/ASTC import is switched
  off, or a DDS source appears.

## DDS sources

None. Zero `.dds` files in the repo (sources are PNG 320 / JPG 73 /
WebP 19 / SVG 22 / EXR 1, including evidence). Good: DDS only carries
desktop BC formats and cannot become ETC2. All `assets/` images have a
committed `.import`; the 218 images without one are `out/` evidence and
`android/build` icons, both outside the export.

GLB-embedded images: `gltf/embedded_image_handling=1` (extract) on all
27 weapon/character/viewmodel GLBs, and the extracted files are exactly
the textures fixed above. Mega AK and the UAL character GLBs contain
zero embedded images (plain/vertex-colour materials), so nothing
bypasses compression there. The SMG hands GLBs do embed images but are
export-excluded.

## Evidence

- Godot 4.7.2 headless `--import` probe on representative flipped
  textures (CAR-15 albedo + normal, character normal): exit 0,
  generated `.etc2.ctex` and `.s3tc.ctex` at 1,398,180 B each per
  1024²+mips texture, and the engine's rewritten `.import` was
  byte-identical to the hand-written one committed here.
- First APK build after merge must run an editor/headless import so
  the `.godot/imported/*.etc2.ctex` files are generated; the committed
  `.import` files already point at the correct variant paths.
- Not verified: on-device look. ETC2 on FPV guns can soften baked
  detail — needs a phone screenshot pass after the next APK, with
  ASTC high-quality as the fallback lever if it reads badly.
