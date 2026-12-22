# Vibrancy retweak (2026-12-22, vibrancy-dec22)

Branch `vibrancy-dec22` off main bb36fc7. Patrick: current look
(shadow/ground/grade softened) TOO DULL vs CODM/Warzone Mobile
reference. Retweak toward reference vibrancy — not dull, not
harsh realistic. Kept: tight contact shadows, textured ground
UV2, no glare blowout, no detached shadow stripes, mobile filmic.

## Diagnosis (centre_lane, viewed + measured)

Mean HSV saturation centre_lane: base 0.143. Reference frame
0.136 overall (ground/sky/HUD dominate) but its containers pop
locally — deep navy, vivid orange, warm cream. Ours were grey:
grade sat 0.88 + contrast 0.99, container mat desaturated every
livery 30% toward grey, neutral-grey ambient/fill washed shade
faces, fog washed mid stacks, sky photo desaturated 30%.

## Rounds (each rendered centre_lane/spawn_east/overview, viewed)

- R1 overshoot: sat 1.08, desat 12%, rich tints -> mean sat
  0.291, navy cobalt toy-blue, ground tan. Rejected by eye.
- R2 pull-back: sat 1.00, desat 20%, navy/orange/steel/teal
  deepened, ground warmth halved -> mean sat 0.232, centre_lane
  lands: deep navy, vivid orange, warm cream, rust tunnel, blue
  sky, warm grey-brown textured ground, tight shadows, no blowout.
- R3/final: rust/teal roofs weathered down (overview toy read).

## Changes

- Grade (graphics_aaa): saturation 0.88 -> 1.00, contrast
  0.99 -> 1.03 (harsh was 1.07), brightness 1.02 -> 1.01,
  exposure 1.03 -> 1.04, ACES white 5.0 kept. Ambient neutral
  grey -> warm bounce (0.78,0.76,0.70), energy 1.30 -> 1.22
  (Medium 1.32, Low warm too). Fog grey -> blue haze
  (0.70,0.77,0.83), density 0.011 -> 0.009, begin 13 -> 16 m.
  Sun near-neutral 2.30 -> warm (1.0,0.93,0.85) 2.45.
- Liveries (arena_neon TINTS): rust (0.48,0.21,0.15), navy
  (0.13,0.24,0.38), orange (0.68,0.35,0.16), cream
  (0.82,0.78,0.68), steel blue (0.24,0.37,0.48), teal
  (0.20,0.34,0.33) replacing grey-brown. Container mat desat
  30% -> 20%, lifts 1.55/1.72/1.42 -> 1.45/1.50/1.30 (same
  panel value, real hue). Tunnel rust/navy richer. SkyFill
  bluer (0.84,0.89,0.95) at 1.65 (was 1.90 grey wash).
  Barrier concrete warm-neutral. Ground tint warm
  (1.03,0.98,0.90), variation warm highs up, cool lows down —
  warm wet apron, not grey-washed, not tan paint.
- Sky shader: zenith richer blue (0.42,0.58,0.78), warm-pale
  horizon, photo desat 30% -> 18%, warm photo grade, warm sun
  glow. Fog/sky haze still matched.
- LUT regenerated (tools/make_warm_film_lut.py): S-curve
  0.035 -> 0.070, warm highlights up, teal shadows softened,
  highlight desat cap down, black lift deepened.
- Tests updated to the new bands: contrast 1.00–1.06 (3 files),
  fog begin 13–18, rich-livery asserts (teal allowed, green
  not), ground tint warm bound b > r*0.85 (old tan fails).

## Measured / viewed

- Captures vib-base / vib-r1 / vib-r2 / vib-final
  (centre_lane, spawn_east, overview, ground_close), each round
  viewed against hud-small / containers-ref / atlas reference.
- Census unchanged: 106,186 tris / 12 meshes (11 merged draws +
  baked lighting) — colour-only change, no new assets/draws.
- test_graphics_aaa 15/15 PASS. GUT visual_env + orm_lut +
  container_end: 14/16 tests, 120/122 asserts; the 2 failures
  are the pre-existing `reverb_bus_enable` engine error in arena
  build, verified identical on unmodified main bb36fc7
  (visual_env alone 4/5 there).

## Honest score vs reference

Colour/vibrancy only: ~5.5/10 dull -> ~7.5/10. Navy/orange/
cream/rust/teal now read at reference saturation, sky blue,
ground warm and textured, shadows still tight, no glare
blowout, not harsh. Not 8: container panels still curtain-like
(Meshy shading), clouds puffy vs reference haze, centre
barrier still plain grey, spawn_east navy still the most
saturated face on the map. No APK built (separate wave).
