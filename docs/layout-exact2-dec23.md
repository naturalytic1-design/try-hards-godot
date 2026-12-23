# layout-exact2-dec23 — centre_lane fixes vs reference

Branch `layout-exact2-dec23` from main `63e98ec`. Reference: Patrick's
CODM container-yard screenshot (top of
`layout-exact-merged-dec23-side-by-side.jpg`), ours bottom. All changes
in `scripts/arena_neon.gd` (+ navmesh regen for the moved solids).
No new draws: every material stays in its existing tint-bake family.

## 1. Black rectangle centre-right foreground — root cause

`SlabPatch` repair slabs in `_add_ground`: 3.5 cm concrete boxes with
near-black tints (0.04–0.065) chosen for the old dark floor. On the
light wet apron the (0, ±8.6) pair read as a hard black rectangle
centre-right foreground (projected centre matches the render pixel
exactly) and a pale slab left. Retinted to mid-grey wet repair
concrete; the centre (0, ±8.6) pair was removed entirely in r4 —
even retinted it read as a warm rectangle in the open apron.

## 2. Jersey barriers front-right

Row pulled 0.9 m toward the apron (gap from the cream stack), raised
1.0 → 1.12 m, depth 0.55 → 0.62 m. Barrier concrete darkened
(0.43 → 0.33 family) so it separates from the cream container behind
it, marker plates paled, contact shadow added under the row.

## 3. Right backdrop / warehouse horizon

Map-1 height caps: south-east row A ≤ 2, row B = 1 (x ≥ 9.45), row C
≤ 2, east rows south half ≤ 2 / row B = 1, SE corner + intermediate
ring ≤ 2. Backdrop tint pattern: slate/navy dominant, steel-blue
rare, no rust. Slate tint (5) darkened 0.25/0.30/0.31 →
0.19/0.24/0.26 so the grey end container at the right edge recedes
and the east warehouse reads behind it.

## 4. Left backdrop

North rows capped ≤ 2, west rows north half ≤ 2, NW corner ≤ 2,
intermediate ring NW ≤ 2. Perimeter wall tint darkened
0.52/0.56/0.66 → 0.44/0.47/0.55 (less pale enclosing band).

## 5. Watchtower + red container

Watchtower scale 1.35 → 1.6, moved bx+8 → bx+7.2 (twin mirrored),
cabin/deck/roof width now follows height. Rust tint (0)
0.48/0.21/0.15 → 0.42/0.22/0.16 (less bright orange, more rust);
DivN_E set back (11, −11.5) → (10.8, −12.0) (gap to connector barrier widens 0.2 → 0.4 m), twin DivS_W mirrored.

## 6. Ground

Albedo 1.04/1.0/0.95 → 0.94/0.95/0.96 (less pale/icy, wet grey,
still light), roughness scalar 1.0 → 0.9, metallic_specular
0.15 → 0.17 (test cap 0.18) for wet sheen.

## Verification

xvfb llvmpipe `map_visual_capture` centre_lane rounds r1–r5 + final
(+ overview/spawn_east), each viewed against the reference.
Black rectangle gone; jersey row readable against the cream stack
(crop-checked); right warehouse reads with open horizon; left
backdrop lower and less pale; watchtower prominent centre-left;
red container darker rust, set back; ground wet grey, less pale.
Navmesh rebaked for the moved solids. GUT scoped: test_arena_neon
10/11 (tri-count assert 110,322 < 80,000 — pre-existing on main,
this change removes backdrop tris), test_visual_env_dec22 3/5 with
the 2 failures being Unexpected Errors from missing imported
GLB/EXR in the fresh-worktree cache, no assertion failures.
Honest score ~7/10 vs reference for this scope.

Remaining gaps: warehouse cladding still reads office-glass;
centre backdrop stacks still saturated blue; red container still
orange-leaning (atlas livery); foreground ground glare patch left;
jersey row does not extend to the right edge like the reference
(third-segment attempts read as a dark block / were occluded).
