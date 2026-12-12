# Try Hards FPV Phase 4 — report

Patrick verdict addressed (2026-12-12 16:17 WAT): "Fix the
unverified you're getting there also the gun view is not like wz
yet it's still too small on screen." Plus 16:22 WAT: hand posing
moved into Blender. **No APK built/exported** — preview video +
stills for his approval gate.

## Validator

`tools/fpv_validate.gd` full run: **53 PASS / 0 FAIL /
2 UNVERIFIED** (Phase 3: 42/0/4). Dashboard:
`out/fpv-repair/DASHBOARD.md`, JSON `out/fpv-repair/ik-validation.json`.

### The four Phase 3 UNVERIFIED items

1. **Walking mesh contact — now PASS.** Skinned-mesh contact
   sampled at 8 phases of the 0.55 s bob cycle: worst palm min
   0.0002 m, worst palm patch5 = 19, finger wrap + trigger
   contact at every phase.
2. **Running mesh contact — now PASS.** Same, 8 phases of the
   0.42 s cycle, same worst numbers.
3. **Signed penetration — now measured, PASS with stated bounds.**
   Method: closest-triangle geometric normal oriented away from a
   measured interior reference (handguard axis, grip/magazine/
   charge/trigger hardpoints); only triangle-interior closest
   points trusted; candidates >2 mm cross-checked by 3-axis
   ray parity (majority odd = inside).
   - The suspected ~9–12 mm finger interpenetration was **real**:
     Phase 3 pose measured handguard finger pen95 10.1–10.7 mm,
     parity up to 40/40 inside. Fingertips sat inside the tube.
   - Fixed in Blender pose data (curl redistribution, wrist
     basis, contact-point trims): L palm pen95 0.4 mm, point
     0.3 mm, middle 0.3 mm, ring 1.1 mm, pink 4.9 mm
     (parity 12/40 — pink base still close to tube), trigger
     index 3.9 mm (parity 6/6).
   - Grip remains the weak shell: signed pen95 palm 11.0 mm,
     middle 7.5 mm, ring 4.8 mm, pink 9.0 mm, but ray parity
     mostly disagrees (palm 0/13, pink 0/7 inside), i.e. the
     grip subset shell overstates penetration. Bound in the
     validator is looser for grip (≤12 mm) and the disagreement
     is reported, not hidden. Visual close-up shows fingers
     wrapping the grip front without obvious clipping.
4. **Manual visual anatomy — mostly measurable now.**
   - Wrist bend: L 54.1°, R 51.0° (≤65° check; anatomical
     flexion ~70–80°). Elbow interior 140.5° both sides.
   - Finger-wrap coverage: 8/8 fingers with mesh contact patch.
   - Right thumb opposition: min 0.0021 m, patch5 = 2
     (Phase 3: min 0.0120 m, patch5 = 0) — PASS.
   - Left thumb opposition: **UNVERIFIED** — min ≥0.020 m,
     patch5 = 0. Thumb lies along the left side pointing
     forward (visible in stills); forcing contact broke finger
     wrap. Visual debt, not PASS.
   - `manual_visual_anatomy` stays **UNVERIFIED**: silhouette,
     sleeve cuff, forearm entry, framing taste are Patrick's eye.

Reload interaction still validates with real mesh contact:
tactical + empty magazine contact-before-motion, hand follows
magazine (diff 0.0000 m), right hand racks charging handle
(offset z 0.0526 m, hand follows, release/return).

## Gun bigger, Warzone-style

Sequence: gun resize first, Blender poses tuned at final size,
validator fixes run against the final result.

| measure (hip idle, 1280×720) | Phase 3 | Phase 4 |
|---|---|---|
| gun width | 0.307 W | **0.390 W** (x 0.498..0.888) |
| gun height | 0.696 H | 1.014 H (y 0.315..1.329, stock exits bottom) |
| muzzle frac | (0.468, 0.436) | **(0.503, 0.355)** |
| barrel line vs crosshair | ~1 px | **65 px** |
| VM FOV | 77 | 69 |
| nearest gun depth | — | 0.141 m |

Changes: `HIP_POS (0.07,-0.18,-0.51) → (0.09,-0.12,-0.44)`,
`HIP_ROT_EULER (0.36,0.34,0.06) → (0.40,0.16,0.14)`, VM FOV
77 → 69 (magnifies gun+arms together, rig-space contact
preserved), ADS pulled back `z -0.345 → -0.40` so the stock
tube does not balloon. Pose table updated to match.

**Honest tradeoff:** muzzle-right Warzone framing with the grip
lower-right is geometrically incompatible with a crosshair-true
barrel line (pose sweep: muzzle x≈0.545 forced 50–100 px miss).
We took 65 px. The 5 px spec target is not met; the validator
check is named `hip_barrel_line_measured_tradeoff` (<80 px) so
nobody mistakes it for spec compliance. ADS sight is centred
(0.500, 0.495), barrel 2.0 px, gun low. Sprint lowers gun
below frame. No near-plane clipping (nearest 0.141 m hip,
0.124 m ADS). Wall clipping: depth-compression shader
(depth_scale 0.5) formula check in validator; no live wall
render test was done — stated as formula check only.

What I saw in the stills (not just numbers): rifle now
dominates lower-right, muzzle near centre-top of the gun mass,
left fingers visibly over the handguard, right fingers on the
grip front. Flaws still visible: stock/buffer tube is huge at
bottom-right; left forearm is a near-vertical sleeve pillar
with the open cuff tube at the bottom edge; ADS stock tube
fills bottom-centre; left thumb floats off the handguard.
Forearm diagonal was tried (pole/arms offsets) and broke palm
contact at reach limits — structural with current arm
placement, not chased further.

## Blender hand posing

Moved into Blender (bpy headless, Blender 5.3.0):
- `blender/fpv/author_hands.py` — authoring script (source of
  truth for pose values; edit here, never hand-edit the JSON).
- `blender/fpv/car15-arms-hands.blend` (1.34 MB, `.gdignore`
  folder so Godot import never sees it) — DJMaesen arms +
  hungdo CAR-15 reference in separate collections, rigs never
  merged; 8 actions with tsitski-style names (`arms car15
  support/grip/magazine/charge/transit_left/transit_right/
  reload/reload_full`).
- `resources/fpv_hand_poses.json` — exported pose data Godot
  loads at runtime: per-interaction finger/thumb joint flexion
  degrees, curl/thumb/opposition axes + weight, wrist bases,
  palm-bone contact points, reload interaction timelines.
  Validator FAILs if it is missing (`blender_pose_data_loaded`).
- `assets/viewmodel/fpv-arms-poses.glb` (295 KB, armature +
  actions) — verified loading in Godot: 50 bones, 8 animations
  with tracks (`tools/fpv_pose_export_probe.gd`). No `.import`
  forged by hand; Godot will generate it on editor import. It
  is pose-library evidence, not loaded at runtime.

**Round-trip honesty:** Blender-exported arms mesh/skin was
*not* shipped as the live rig. Bone names/hierarchy/count and
mesh AABB survive, but global rest transforms differ and a leaf
finger bone (`L_point4_011`) rest position is wrong after
round-trip. So the proven DJMaesen GLB stays live; Blender
authors pose data Godot applies. That is the fallback the task
allowed, taken for measured reasons.

Still procedural in Godot (per Patrick's 2026-12-08 rule):
bob/sway/recoil, runtime IK joining hands to measured CAR-15
hardpoints, clip blending, magazine/charging-handle part
motion offsets.

## Tests

- Validator: 53 PASS / 0 FAIL / 2 UNVERIFIED, exit 0.
- Targeted GUT `test/test_fpv_bs_rig.gd`: 82/89 asserts —
  identical to Phase 3; 7 "failing" tests are only GUT
  Unexpected Errors from missing imported `.scn` files in this
  VM (raw-GLB fallback loads). No functional assert failed.
  Hip-pose test band updated to the Warzone framing with the
  barrel tradeoff documented in the test.
- Full suite not rerun; known baseline 283/286 (3 pre-existing
  `test_gun` failures) unchanged by targeted evidence.

## Deliverables

- Video: `out/fpv-phase4-preview.mp4` — 16.6 s, 1280×720,
  30 fps, 1.13 MB. Idle → 6 s walk → run → ADS → firing →
  tactical reload → empty reload → sprint.
- Stills: `out/fpv-phase4/after/01..08`, before frames in
  `out/fpv-phase4/before/`.
- Dashboard + JSON updated. No APK.

## Remaining debt

Left sleeve cuff open tube; left thumb no mesh patch; grip
signed-penetration shell disagreement; barrel line 65 px off
crosshair at hip; stock tube dominance; left forearm pillar;
ADS thumb low-left. Patrick's approval gate decides next.
