# Shadow + grade softening (2026-12-22, shadow-grade-dec22)

Branch `shadow-grade-dec22` off main 94e8693. Scope: shadows +
contrast/grade only. Ground texture/material is a sibling's scope
— the only `_add_ground` hunks here are dark-overlay alphas
(joints/tar/stain/wash) that were reading as detached shadows.

Patrick: "contrast off, looking too realistic, the shadow is too
far / detached not looking like a shadow." Reference: CODM/Warzone
Mobile container yard, soft overcast.

## Root causes (probe-verified, centre_lane)

1. **The long dark stripes were not shadows at all.** Hiding
   BakedLighting left the foreground cross stripes untouched;
   hiding the paint draw removed them. They are the concrete
   expansion joints: near-black (0.03) at alpha 0.90, 0.34 m wide,
   near-continuous on a 7 m grid — plus tyre tracks sharing the
   same material. A joint read as a detached shadow stripe.
2. **Baked cast shadows were physically long + near-black.**
   True 42° projection = 1.11 m of shadow per metre of height
   (2.9 m off one container, 5.8 m off a stack), core alpha 0.42
   in unshaded warm near-black (0.03,0.02,0.015) — dark slabs
   floating away from bases, not overcast contact shadows.
3. **Stacked darkening**: contact seam (alpha to 0.76) + cast hull
   + detail-decals ground stains (0.4–0.65) + tar/stain/wash
   overlays + SSAO 2.15 all piled at bases into black pools with
   straight edges; backdrop contact quads alpha 0.62 near-black.
4. **Harsh grade**: sun key 2.85 vs ambient 1.12/fill 1.75
   (direct-dominant, roofs/sky blown), contrast 1.07, saturation
   0.95, exposure 1.06, LUT S-curve + tiny black lift, sky photo
   gamma-lifted bright with a 2.4-strength sun-glow core.

## Changes

- Joints: alpha 0.90 -> 0.20, colour lifted to 0.13 grey, width
  0.34 -> 0.18 m (tyre tracks/cracks soften with the same mat).
  Tar 0.45 -> 0.34, stain 0.60 -> 0.44, wash 0.42 -> 0.30 alpha.
- Baked shadows (graphics_aaa add_static_gi): length faked short
  1.11 -> 0.62 m/m (direction still matches sun/sky glow), core
  alpha 0.42 -> 0.26, tip fade 0.52 -> 0.68, penumbra widened
  (0.58–1.02 -> 0.85–1.55 m), shadow colour cool sky-lit
  (0.09,0.10,0.12). Contact seam peak 0.68/0.76 -> 0.60/0.66,
  rings widened [0.03,0.24,0.68] -> [0.12,0.38,0.95] so the dark
  line clears the Meshy sill overhang and is visible at the base.
  Detail-decals ground stains 0.4–0.65 -> 0.26–0.44, wall grime
  0.62/0.45 -> 0.50/0.36. Backdrop contact mat alpha 0.62 -> 0.46.
- Grade: sun 2.85 -> 2.30 near-neutral, SkyFill 1.75 -> 1.90,
  ambient 1.12 -> 1.30 (Medium 1.40) — diffuse-dominant overcast
  ratio. Contrast 1.07 -> 0.99, brightness 1.02, saturation
  0.95 -> 0.88, exposure 1.06 -> 1.03, ACES white 4.6 -> 5.0,
  SSAO 2.15 -> 1.65. LUT regenerated: S-curve 0.10 -> 0.035,
  black lift ~0.01 -> ~0.023 (tools/make_warm_film_lut.py).
- Sky shader: zenith/horizon deepened, photo x1.02 -> x0.93,
  sun glow core 2.4 -> 1.3, halo 0.34 -> 0.24.
- Tests: three `contrast > 1.0` assertions updated to the soft
  0.95–1.02 band (test_graphics_aaa, test_visual_env_dec22,
  test_orm_lut_decals).

## Measured / viewed

- Captures sg-before / sg-r1 / sg-r2 / sg-final (centre_lane,
  spawn_east = owed-glare angle, overview), each round viewed.
  Round 1 still showed the joint cross + slab pool under the
  barrier; round 2 joint/stain softening fixed both.
- Census (all merged meshes + BakedLighting + DetailDecals):
  106,186 tris / 12 draws before and after — unchanged.
- Tests: test_graphics_aaa 15/15 PASS (fails=0);
  GUT test_baked_lighting_dec22 8/8 + test_orm_lut_decals 7/7;
  GUT visual_env+visual_depth+container_end 7/13 tests,
  67/74 asserts — identical before and after (pre-existing
  ground-material assertions vs Meshy ground, sibling scope).

## Honest score vs reference

Shadow/grade only: ~5/10 -> ~7/10. Stripes gone, contact shadows
tight and soft under containers, muted overcast grade, sky no
longer blown. Not 8: ground still smooth/painted (sibling scope),
Meshy container sill still shows a bright gap under some bases
(mesh placement, not shadow), sky still pale at the sun side,
container metal still curtain-like. No dynamic shadow map was
added — baked sun stays (Patrick 2026-12-20), so no acne/
peter-panning class exists to tune.
