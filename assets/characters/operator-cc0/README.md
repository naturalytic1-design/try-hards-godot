# Operator body (CC0)

`operator_body.glb` — third-person operator body for the default outfit.

- Source: "Special Forces Soldier" by Mint, CC0 1.0 Universal —
  https://mint.gg/free-3d-models/special-forces-soldier
  (static mesh as published: 19,148 triangles, no rig, 3 textures).
- Derivative built by `tools/build_operator_cc0.py`: body decimated
  to 6,400 triangles, diffuse+normal textures at 512 px (lifted
  toward dark olive), skin weights transferred from the UAL
  mannequin posed to the source A-pose, bound to the UAL 65-bone
  skeleton with an A-pose bind. Includes an `OwnLegs` subset mesh
  (legs/boots) for the owner slide/mantle/prone legs view.
- Colour fix 2026-12-21 (`tools/recolor_operator_glb.py`, same
  rules mirrored in the build script): source diffuse painted the
  boots pale yellow/tan — recoloured to dark brown-olive keyed to
  luminance; kit taken slightly darker/greener olive; chest accent
  tab muted from saturated orange to rust and shrunk 20%; backpack
  narrowed/shortened/deepened so it stops reading as a slab.
  Triangle count and 512 px texture cap unchanged.
- Backpack: "Backpack (FPS Guns and Shooting Range)" from
  3DAssets.dev, CC0 1.0 —
  https://3dassets.dev/assets/fps-weapon-set-and-firing-range-backpack-cfdca16b
  (1,008 triangles, fitted + skinned to spine_02/03 in the same
  build). Plus a 12-triangle orange accent tab modelled in the build
  script. Whole visible body: 7,420 triangles (5-8k TPV budget).
- Licence: CC0 1.0 Universal — commercial use, modification and
  redistribution allowed, no attribution required. Credited anyway in
  `CREDITS.md` / `SOURCES.md`.
