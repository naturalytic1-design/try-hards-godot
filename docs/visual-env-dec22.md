# Environment visual gap pass (2026-12-22, worker A)

Branch `visual-env-dec22` off main 118c6cc. Scope: ground wet
reflective variation, lighting contrast, atmosphere haze + sky,
cooler filmic grade. No geometry/layout/collision change, no new
draws, no placeholders, no yellow. Judged on
`tools/map_visual_capture.gd` centre_lane/overview/spawn_east/
flank_north before/after against
`~/workspace/your_files/validation-dec22/` CODM Shipment refs.

## Diagnosis (before frames + code)

- Sky was dark storm slate with white puffs over a beige horizon
  band; fog warm beige and barely visible inside the arena.
- Ground warm tan-brown smooth gradient at eye height; markings
  fresh bright white; puddles invisible. Root cause found in
  code: puddle material roughness 0.07/specular 1.0 never reached
  the screen — the tint-bake merge folds the whole paint family
  into ONE shared material (first encountered = markings,
  roughness 0.38), so only puddle albedo survived.
- Whole frame warm-tan washed (sun 1.0/0.85/0.68, warm ambient,
  warm-highlight LUT, saturation 0.84): containers beige/grey
  vs CODM saturated red/green/blue.
- Contact seam weaker than the cast-shadow blob: large soft dark
  pool centre-frame, boxes still floated at the contact line.
- Budget at 118c6cc measured 115,460 tris / 14 meshes — already
  over the 115k tri cap before this pass.

## Changes

- Sky shader: brighter steel-blue zenith, cool pale horizon
  matching fog, less photo desaturation, cooler photo grade,
  lifted storm-dark zenith, wider horizon haze melt, clouds kept,
  wider sun haze halo, less-orange glow.
- Fog: cool blue-grey (was warm beige), begins 13 m (was 16),
  ends 72 m, density/height-fog/sun-scatter up — far stacks now
  separate in haze inside the arena.
- Grade: saturation 0.84 -> 0.88 (containers pop), contrast
  1.12 -> 1.15, ACES white 4.0 -> 5.5 (sunlit wet ground/roofs
  roll off), LUT regenerated cooler (teal shadows stronger,
  highlights near-neutral, cool-black lift).
- Sun/shade separation: cooler stronger key (3.00), SkyFill
  1.75 -> 1.60 cooler, ambient cooler + 1.12 -> 1.05 (Medium
  1.14). Shade stays readable — checked flank_north.
- Ground: dark cool wet asphalt albedo, roughness 0.86 -> 0.80
  so the ORM green swings sheen patches vs matte, larger
  crack/patch tile (2.9 m) + aggregate detail so features
  survive grazing mip blur, normal relief up, variation field
  damper lanes + cool-blue damp lows.
- Paint family is now wet as one shared material (zero extra
  draws): roughness 0.38 -> 0.32, specular up; markings cooler
  and more worn (alpha down), tar darker wet patches, puddles
  sky-mirror slate (lighter than asphalt — dark tint was
  invisible), bigger, +2 rotational-pair spots.
- Contact AO: seam darkest at the contact line (0.66 -> 0.68,
  directional), cast core down + tip fade harder, SSAO tighter
  radius/intensity, reflection probe 0.65 -> 0.70.
- Tri diet paying for puddles and the pre-existing overage:
  soft-stain segments 10 -> 8 (rim alpha 0, jittered outline).

## Measured (centre_lane, same camera)

- Sky sample RGB 0.436/0.444/0.475 -> 0.443/0.499/0.583
  (brighter, bluer, not storm grey).
- Ground sample 0.418/0.354/0.303 -> ~0.30/0.28/0.27
  (darker, cooler, less tan).
- Sun-glint blowout fraction bottom-left 0.177 -> 0.204: still
  slightly worse than before (separation cost; rounds at
  roughness 0.60/0.72 measured 0.55/0.30 and were rejected).
- Map1: 14 meshes / 114,790 tris (was 14 / 115,460) — inside
  <=14 draws and <115k tris. Static merge still 13 draws +
  BakedLighting.

## Honest score vs CODM reference

Environment only: ~5/10 -> ~6.5/10. Sky/haze/grade are now in
the CODM family (pale hazy daylight, cool distance, containers
pop in overview). Not 8: no SSR in Compatibility and the shared
paint material caps puddle reflection at a sheen — puddles read
as slate patches, not sky mirrors with container reflections;
ground texture still smooths out at grazing angle (anisotropy
capped at 2 for the 2019 phone); foreground cast-shadow pool
still large; perimeter wall still tan-bright; apron beyond the
walls still pale. A dedicated wet draw (+1) would need a draw
diet elsewhere (e.g. folding DetailDecals into BakedLighting)
— left for the merge owner so parallel branches do not each
spend the same draw.

## Verification

- Captures envbefore / envafter1-4 / envfinal (centre_lane,
  overview, spawn_east, flank_north), each round viewed;
  round 1 (pale ground, blowout) and round 2 rejected on sight.
- GUT test/test_visual_env_dec22.gd (wet ground, paint family,
  variation, grade/haze, budget).
