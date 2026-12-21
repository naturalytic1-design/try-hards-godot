# Visual redo worker B — ground + containers + decals (2026-12-21 night)

Scope: `scripts/arena_neon.gd` (`_add_ground`, `_ground_mat`, `TINTS`,
`_tint_mat`, `_add_signage`, `_ground_decals`),
`tools/make_signage_atlas.py` + regenerated
`assets/textures/signage_atlas.png`. No layout/collision/spawn,
skyline/perimeter, or graphics changes. No new textures (existing
CC0 Poly Haven set + original atlas only), no yellow, no placeholders.

## Changes
- **Cyan lines + pink/blue base slabs removed entirely.** All ground
  paint is worn off-white (alpha 0.34/0.20), split into seeded
  2.2–3.8 m dashes with gaps and missing dashes. Legacy map-def
  colour keys are remapped/dropped in `_add_ground` (`cyan` → faint
  white, `rust`/`blue` slabs skipped) so Dry Dock inherits the rule
  without a catalog edit. Base bay ticks replace the slabs.
- **Darker asphalt:** ground tint 0.84 → 0.43 neutral, uv scale
  0.16 → 0.30, normal 0.6 → 0.85 (aggregate/cracks read at eye
  height). Apron darkened/cooled (0.42 warm → 0.26/0.29/0.35).
- **Ground breakup:** 14 tar-repair/puddle-sheen patches (dark,
  alpha 0.34, paint family roughness 0.52 / specular 0.45 — cheap
  sheen, same tint-bake draw), broken gravel/dirt strips along all
  four wall bases, 19 larger oil/dirt decals (2.7–4.2 m, rotational
  pairs), dirt/contact wash under every ground-level container and
  barrier (baked grounding, no dynamic shadows).
- **Container tints desaturated/darkened** toward the reference:
  faded rust (0.80/0.68/0.64), dull blue (0.44/0.58/0.74),
  grey-green (0.46/0.54/0.48), brown-grey replacing orange
  (0.66/0.54/0.43, now on the desaturated albedo), charcoal
  (0.60/0.62/0.64), slate teal-grey (0.40/0.50/0.50). Crate wood
  muted; barrier concrete is stained grey (cool tint 0.42/0.47/0.58
  cancels the warm concrete albedo — centre barrier no longer tan).
- **Hazard bands removed** from containers, barriers, cladding and
  platforms. Only a thin (1.15 × 0.13 m), heavily weathered,
  low-contrast strip remains at the tunnel mouths. Barriers get an
  oil/grime base wash instead.
- **Unit codes smaller + more weathered:** decal width 0.58 → 0.40
  of container length (max 2.3 m), atlas code type ~30% smaller at
  lower alpha, heavier chipping across the atlas; ground numbers
  and chevrons faded; oil region redrawn sparse/broken dirt-grey
  (iter1 solid-black blobs rejected on render).

## Verification (renders viewed, 4 iterations)
Capture: `tools/map_visual_capture.tscn`, tags `v2g1`–`v2g4` in
`out/map-visual/`. Static merge in this worktree: **549 meshes →
11 draws** (Iron Rift GLB dressing + sky HDRI are not imported in
this tree, so sky renders dark grey and ambient is flatter than the
merged game; wave-2 measured 13 draws fully imported and this pass
adds no material/tint-bake group, so the merged count is unchanged
by construction). Added geometry is ~200 quads (~400 tris);
removed hazard quads offset part of it. Tris not re-measured in
this tree.

## Remaining defects (honest)
- Oil/dirt decals still read speckled-dark under this tree's
  missing HDRI ambient; needs a re-check in the fully imported
  merge (worker A grade will shift all of these values).
- Tar sheen patches can show a rectangular edge at glancing sun
  angles (spawn_east foreground).
- Tunnel rust is still the most saturated surface (close to the
  reference's sunlit rust container, but watch it under the new
  grade). Shadow-side blue/grey containers read very dark without
  sky IBL — do not re-lift tints until seen with HDRI + grade.
- Perimeter walls remain tan (worker C scope); the shared barrier
  concrete tint change also greys wall caps/pilasters.
- Ground numbers render rusty-orange in overview (pre-existing,
  signage material lighting) — not addressed here.
