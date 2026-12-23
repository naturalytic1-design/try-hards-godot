# Lighting match reference (2026-12-23)

Patrick: layout OK, ONLY lighting. No layout/camera/position change.
Reference: soft overcast, warm grey-brown wet ground darker midtone
elongated sheen, cloudy grey sky, muted containers, soft contact
shadows, depth haze. Ours: pale blue-white mottled ground, white
specular hotspot, flat pale sky, oversaturated orange, weak shadows.

## Changes (values)
- Sun (graphics_aaa apply_sun): energy 2.45 -> 1.90, colour
  (1.0,0.93,0.85) warm -> (0.99,0.97,0.94) neutral, angular
  distance 0.35 -> 3.0 (big soft source). Direction unchanged
  (baked shadows agree).
- SkyFill 1.65 blue-grey -> 1.40 neutral (0.92,0.93,0.94).
- Ambient energy 1.16 -> 1.08 (Medium 1.26 -> 1.16, Low 1.62 ->
  1.42), colour warmer (0.80,0.77,0.69). Reflection probe
  intensity 0.70 -> 0.50.
- Grade: exposure 1.04 -> 1.00, saturation 1.00 -> 0.88,
  contrast 1.03 -> 1.05, brightness 1.01 -> 1.00, ACES kept.
  LUT regenerated near-neutral (teal shadows were bluing ground).
- Fog: blue-grey -> warm grey (0.62,0.62,0.60), density
  0.009 -> 0.013, begin 16 -> 12, end 72 -> 58, sun scatter
  0.28 -> 0.16, sky affect 0.12 -> 0.18.
- Sky shader: zenith/horizon greyer, photo desaturated 0.28
  toward grey, sun-patch compression stronger, painted glow
  halved. Cloudy grey deck, no white blow toward sun.
- Ground: tint (0.90,0.91,0.92) cool pale -> (0.95,0.90,0.83)
  warm; roughness map regenerated with floor 0.50 (was 0.24
  mirror lows = hotspot), specular 0.17 -> 0.13, normal
  0.42 -> 0.34. Paint/puddle family specular down, puddle
  warm-grey not blue mirror.
- Containers: tints muted (orange blue channel up, navy/cream
  deeper), grey-mix 20% -> 32%, specular 0.22 -> 0.14 both
  container paths, steel normal 0.18 -> 0.15, metallic 0 kept.
- Contact shadows: core alpha 0.26 -> 0.35, seam 0.60 -> 0.66,
  length 0.62 -> 0.48 m/m (hugs base), penumbra wider
  (1.05-1.90 m). Same merged mesh, no new draws/tris.

## Verification (xvfb llvmpipe, map_visual_capture centre_lane)
Rounds lr-base -> lr-r1 (audit values, too dark ground 0.22) ->
lr-r2 (0.37) -> lr-r3 -> lr-final, each viewed vs reference.
Final centre_lane measured: ground fg RGB 0.458/0.456/0.437
p90 0.578 (reference 0.45/0.43/0.43 p90 0.56; base pale blue
0.469/0.482/0.499 with white hotspot), sky 0.71/0.72/0.74 grey
(base 0.67/0.71/0.77 blue), orange muted matte, hotspot gone,
soft contact pools under stacks, depth haze on backdrop.
Budget unchanged: 27 stored meshes / 110,322 tris (test log).
Scoped GUT (visual_env, lod_sharpen, graphics_aaa): 8/12 tests,
225/229 asserts before the normal_scale guard update; failures
are pre-existing fresh-worktree import-cache Unexpected Errors +
reverb_bus_enable (same class documented in ground-sky-matte).

## Remaining gaps (honest ~7.5/10 lighting)
Sky cloud detail still faint/flat vs reference textured deck;
ground mottling stronger than reference smoother wet apron;
navy shade faces still dark in spawn_east; no true wet
reflections (Compatibility, probe only).
