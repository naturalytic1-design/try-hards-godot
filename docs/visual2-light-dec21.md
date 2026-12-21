# Visual2 light — warm late-afternoon grade + grounding (2026-12-21)

Scope: `scripts/graphics_aaa.gd` only. Baked sun kept (no dynamic
shadow map on any tier).

## Root cause found while iterating

The baked footprint/contact mesh was **not rendering at all** inside
the arena: its hull winding faces away from above, so default
back-face culling ate the whole grounding layer at any alpha
(verified in the light1 capture — no footprint visible anywhere).
Fix: `cull_mode = CULL_DISABLED` + `render_priority = 1` on the
baked-lighting material (one flat merged mesh, still 1 draw).
With culling off the layers stack, so alphas were rebalanced to
composite values, not single-layer values: shadow-only ground
darkens ~0.55, base seam deeper, ground texture still reads.

## Grade (toward the hazy warm reference, away from noon blue)

- Saturation 1.10 -> 0.92 (`BASE_SATURATION` const; low-HP ramp
  lerps from the same constant, 0.92 -> 0.30).
- Contrast 1.09 -> 1.14, brightness 1.02 -> 1.00.
- Sky panorama energy 1.35 -> 1.05; procedural fallback warmed
  (top 0.30/0.43/0.58, horizon 0.88/0.80/0.68, energy 0.85).
- Fog: blue-grey (0.74/0.78/0.84) -> warm haze (0.83/0.77/0.66),
  energy 0.95, sun scatter 0.28 -> 0.38, depth 24–100 m
  (was 30–110), sky_affect 0.12 -> 0.36 (0.55 erased the sky to
  flat beige in light1; 0.36 keeps clouds, warms the horizon),
  height density 0.012 -> 0.010.
- Ambient: High (sky) 1.30 -> 0.82, Medium 1.88 -> 1.12, Low
  flat colour blue (0.62/0.70/0.84 @1.28) -> warm grey
  (0.60/0.56/0.49 @0.95). Initial env ambient 1.05 -> 0.82.
- Sun: (1.0/0.90/0.78 @2.55) -> warmer/stronger key
  (1.0/0.85/0.68 @2.75). Shadow sides keep depth; SkyFill
  (arena, untouched) still lifts them blue-grey on High.
- Reflection probe intensity 0.92 -> 0.65 (blue wash off sides).
- Glow: intensity 0.35 -> 0.25, bloom 0.06 -> 0.03,
  HDR threshold 1.05 -> 1.20 (sun/emissive only, not clouds).
- SSAO (High only, unchanged gating): radius 1.1 -> 1.6,
  intensity 1.35 -> 1.60, power 1.4 -> 1.6, detail 0.6 -> 0.8,
  horizon 0.06 -> 0.08, sharpness 0.92 -> 0.85,
  light_affect 0.25 -> 0.15.

## Baked grounding

- Core footprint alpha 0.24 -> 0.42, warm near-black
  (0.03/0.02/0.015) instead of void black.
- Penumbra: 1 step (grow 0.45, alpha 0.10) -> 4 steps
  (grow 1.25/0.90/0.60/0.35, shadow-length x1.27/1.19/1.12/1.06,
  alpha 0.025/0.045/0.07/0.10; two steps banded in light3).
- Contact AO: 1 step (grow 0.55, alpha 0.30) -> 3 steps
  (grow 0.85/0.55/0.30, alpha 0.10/0.12/0.14).

## Verification

- Captures `out/map-visual/light{1,2,3,4}-*.jpg` (1600x900,
  High tier via map_visual_capture), each viewed; light4 is final.
  Note: this worktree's import cache lacked the sky EXR at first
  (light1/light2 sky was the missing-texture gradient); copied the
  imported sky cache from try-hards-mapvisual before light3, so
  light3/light4 judge the real sky. Skyline GLB dressing also
  fails to load in this capture environment (pre-existing,
  outside this scope).
- Tier check script: apply_level 0/1/2 round-trip — Low ambient
  0.95 colour/no fog/no grade/no SSAO/glow, Medium 1.12 sky +
  fog + grade, High 0.82 sky + fog + grade + SSAO + glow;
  low-HP saturation 0.92 -> 0.30; sun shadow_enabled=false.
  Low still has no grade/fog by tier design, so its sky is the
  most saturated of the three (pano 1.05 is the only brake).
