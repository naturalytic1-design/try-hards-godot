# Ground / sky / container matte (2026-12-23)

Patrick vs layout-twin side-by-side: ground dark noisy cracked
brown-black, sky washed white, right container metallic silver
curtain. Scope: materials/grade/lighting only — no layout,
camera or collision change.

## Root causes measured
- Ground albedo mean 0.31 warm brown (`ground_wet_diff_1k`),
  normal_scale 1.05 crack relief, vertex variation lows 0.68,
  dark tar/stain/grime overlays: centre_lane foreground ~RGB 77.
- Sky shader gamma-lifted the overcast panorama
  (`pow 0.72 * 0.80`, desat 0.16, pale gradient, wide horizon
  melt): sky ~RGB 197-215, cloud detail washed out; toward-sun
  spawn_east sky 240 white (painted glow + photo sun patch).
- Meshy container roughness map averaged 0.486 at scalar 1.0
  (shiny panel), metallic 0.04; backdrop steel roughness
  0.85 x 0.66 map = 0.57, normal 0.38, specular 0.28;
  generic PBR specular 0.55 (glossy barriers).

## Changes
- `tools/make_ground_wet.py` regenerated: light wet grey albedo
  (mean 0.36/0.34/0.33, faint warm), crack/oil/damp/noise
  contrast halved, roughness wet lows ~0.26 / dry ~0.78.
  Ground material normal 1.05 -> 0.42, specular 0.15, coarser
  detail grain; vertex variation subtle (range 0.25); tar /
  stain / wash / grime / joint overlays faint; puddles
  sky-slate.
- Sky shader: no gamma wash (`pow 0.92 * 0.72`), near-neutral
  blue-grey cast, zenith/horizon blue-grey, narrower horizon
  melt, compressed photo sun patch, faint painted glow.
  Fog colour matched to horizon, sun scatter 0.35 -> 0.28.
- Containers matte: `tools/make_container_matte_rough.py`
  remaps rough map 0.49 -> 0.74 mean (idempotent guard);
  metallic 0.0, normal 0.18, specular 0.22 kept. Backdrop
  steel normal 0.18 / specular 0.22 / roughness 1.0 x map.
  Generic PBR specular 0.55 -> 0.28. Tints: navy darker
  (lift 1.50 -> 1.32), orange/steel-blue desaturated, cream
  warmer, slate darker-readable. SkyFill near-neutral.

## Verification (xvfb llvmpipe, map_visual_capture)
Rounds base -> r4 centre_lane (+ spawn_east / ground_close),
each viewed against the reference:
- ground foreground RGB 77 -> 131 neutral grey, mid 86 -> 127,
  wet sheen streaks, subtle joints/stains, no fg blowout.
- sky centre_lane ~197,206,215 washed -> 164,183,208 pale
  blue-grey with cloud detail; spawn_east toward-sun 240 -> 221.
- right slate container: silver curtain -> dark matte;
  blue dark matte, orange matte, cream reads cream.
- GUT scoped (visual_env, visual_depth, lod_sharpen,
  container_end): 17/20 tests, 278/281 asserts. Remaining 3
  failures are Unexpected Errors / reverb_bus_enable from the
  fresh-worktree import cache in untouched paths. Variation
  range guards updated 0.35 -> 0.18 (smooth apron, measured
  0.25); steel specular guard 0.28 -> 0.22.

## Remaining gaps (honest ~7/10 for this scope)
Ground still mottled dry patches vs reference smoother wet
reflective apron; sky cloud detail faint and toward-sun still
pale; slate end door keeps a soft vertical gradient; cream
stack mostly occluded in centre_lane (layout, out of scope);
navy shade still saturated in spawn_east.
