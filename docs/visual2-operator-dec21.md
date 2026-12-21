# Operator boots/kit colour fix (2026-12-21, visual redo worker D)

Defect (coordinator-viewed contact sheet): bright yellow/tan boots,
flat kit, saturated orange chest tab, slab backpack.

## Root cause
Boots were not a material tint: the Mint CC0 source diffuse paints
them pale yellow/tan (large pale islands, 10.4% of the 512 diffuse),
and the build script's olive lift brightened them further. The
source GLBs (Mint body, 3DAssets backpack) are not in the repo, so
the shipped derivative GLB was patched directly and the identical
rules mirrored into `tools/build_operator_cc0.py` for any future
from-source rebuild.

## Changes (`tools/recolor_operator_glb.py`, idempotence-guarded)
- Boot texels (R>100, G>B*1.28, R-G<45 — the R-G gap excludes skin)
  recoloured to a dark brown-olive ramp (base 52/46/34) keyed to
  source luminance, so boot shading survives. No yellow remains.
- Kit texels taken slightly darker/greener olive (x0.90/0.94/0.88);
  body material roughness 1.0 (glTF default) -> 0.88 for faint sun
  sheen variation.
- Chest accent tab: saturated orange (1.0/0.42/0) -> muted rust
  (0.18/0.05/0.015 linear), mesh shrunk 20%.
- Backpack: x0.88/y0.92/z1.08 about centroid, dropped 0.02, tapered
  toward the top (x0.82 at top), material lifted a touch toward
  olive. Positions only — skin weights/rig untouched.
- Triangle count unchanged (9,331 incl. OwnLegs duplicate; visible
  body 7,420 as before), diffuse stays 512, CC0 notes kept in
  `assets/characters/operator-cc0/README.md`.

## Verification
Two render iterations viewed (Blender Cycles contact sheet,
`out/operator-cc0/contact-sheet-visual2.jpg`): boots dark brown in
all four angles, tab reads as a dull patch, kit darker olive.
The Godot `tools/operator_capture.tscn` route could not run in this
fresh worktree: editor `--import` stalled at 26/~511 resources for
10+ min under swarm CPU contention (killed), so in-engine posed
shots (idle/run/crouch) still need one capture pass after merge in
a worktree with a completed import.

## Honest score / remaining
Colour pass: 7/10 vs reference palette. Remaining: backpack face is
still flat slab geometry (taper helps silhouette only; real fix is a
better pack model or modelled pouches/straps), kit still reads flat
in shadow (texture is one 512 diffuse, no roughness map), NVG lenses
bright green dots. None of these were in this worker's scope beyond
cheap tweaks.
