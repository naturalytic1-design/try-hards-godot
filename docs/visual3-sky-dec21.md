# Visual3 sky — warm late-afternoon graded panorama (2026-12-21)

Branch `visual3-sky` off `70d22b1`. Scope: `shaders/late_afternoon_sky.gdshader`
(new), `scripts/graphics_aaa.gd` (sky + fog), `scripts/lobby_stage.gd`
(warm ambient/key), `tools/sky_probe_capture.*` (new), `test/test_graphics_aaa.gd`.

## Dry Dock dark void: root cause proven, fixed

Not a map bug and not the EXR itself. `ResourceLoader.exists(SKY_HDRI)`
passes on the source `.exr` even when `.godot/imported/` lacks the
imported cache (fresh capture worktree); `load()` then returns null
and `PanoramaSkyMaterial` with a null panorama renders a black void
sky. Verified by hiding the imported sky cache: texture-loaded check
failed, everything else passed. With cache present Dry Dock's sky was
identical to Container Yard's. Fix: load first, null-check the
result; on failure the shader runs gradient-only (`use_pano = 0`) —
degraded, never void (verified: `out/sky/skynocache-west.jpg`).

## What changed

- Panorama kept (Patrick 2026-12-17: flat procedural was "trash"),
  now graded by a cheap sky shader: one texture sample
  (`textureLod` 0.75, also kills the equirect seam) + mixes,
  Compatibility-safe, same 1K ETC2/ASTC texture, no new asset.
- Cloud softening: gamma lift + highlight roll + 42% desaturation +
  warm tint + shadow lift, so puffs read warm-grey late-day cloud
  instead of white cartoon shapes on grey-blue.
- Warm gradient under the photo (peach horizon → steel-blue zenith);
  photo melts 88% into it at the horizon and 55% at the zenith, so
  the beige horizon band and overhead cartoon puffs are gone.
  Below-horizon fades to warm ground haze, not dark void.
- Sun glow painted in-shader on the real sun direction
  `SUN_DIR = (-0.426, 0.669, 0.609)` (arena sun yaw -35 / pitch -42,
  the same sun baked footprints use): tight warm core + peach halo,
  no yellow. Panorama yaw (12°) moved into the shader; the
  photographed sun, painted glow, key light and baked shadows agree
  (probe sunward view: single disk centred on the sun direction).
  SkyFill can no longer draw a second disc (glow ignores lights).
- Fog matched to the horizon haze (0.79/0.74/0.66), sun scatter
  0.38 → 0.45, `fog_sky_affect` 0.18 → 0.08 (shader owns the horizon
  melt; fog washing the sky too double-flattened it).
- Lobby: studio backdrop kept (no map in lobby), ambient blue-grey
  → warm neutral, key light warmed to the arena sun family.
- Both maps share `GraphicsAAA.make_world_environment()`, so both
  get the sky; verified on each.

## Verification (all viewed)

- Probe iterations `out/sky/sky{1,2,3}-{west,sunward,east,overview}.jpg`
  (sky1 had the equirect seam + dark slate zenith; fixed by sky3).
- Full maps via `tools/map2_capture.tscn`, High tier, 1600x900:
  before `skybefore-dd-*` (+ yard centre/flank), after
  `skyafter-yard-*` and `skyafter-dd-*` (spawn/overview both maps
  viewed). Sheet: `out/sky/visual3-sky-before-after.jpg`.
- Honest score: sky 8/10 in-map. Warm late-afternoon read, horizon
  melts into fog, sun glow upper-left at spawn matches shadow
  direction. Remaining: cloud shapes are still the photo's puffs
  (softened/warm, not wispy), anti-sun zenith is grey-slate.
- `test/test_graphics_aaa.gd`: 15/15 PASS, fails=0 (baseline had 2
  pre-existing fails: fog/grade asserted at Low-tier defaults;
  assertions now match tier semantics + new sky checks).
- No phone run; llvmpipe captures only. Shader cost is one sample
  per sky pixel; no new texture memory.
