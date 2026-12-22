# Renderer decision + baked lighting (aaa-renderer-lightmap, 2026-12-22)

Decision: **stay on Compatibility (`gl_compatibility`, GLES3) for
desktop and mobile.** Not guidance dogma — measured below against
the 2019 low-end phone floor, with explicit switch criteria.
Baked lighting upgraded in the same pass: layout-aware vertex
AO/GI tint + Dry Dock interior ReflectionProbe.

All captures: `tools/renderer_bake_capture.tscn` (fixed cameras,
960×540, High unless stated), output `out/renderer-decision/`.
Software rendering only — llvmpipe (OpenGL) / lavapipe (Vulkan) on
this VM, **not a phone**. Nothing here proves device performance.

## Mobile renderer: what was actually tested

`--rendering-method mobile` on the real maps (Godot 4.7.2):

| Attempt | Result |
|---|---|
| Yard, High, 960×540 | Vulkan 1.4.318 Forward Mobile on llvmpipe started, arena built + merged (2,492 meshes → 12 draws), then OOM-killed (rc 137) at first frames in this 6 GB VM cell |
| Yard, Medium, 640×360 | Same: built + merged, OOM-killed at first frames |
| FX rig, Medium, 640×360 | Timed out (300 s) under memory pressure |
| Later retries | VM instance lost its Vulkan ICDs; engine fell back to OpenGL Compatibility with a warning — those frames are Compatibility, not Mobile, and were discarded |

So: **no Mobile frame of the real scene was captured.** The OOM is
a software-Vulkan-in-a-small-cell artifact, not evidence about a
phone. What the attempts did prove, from engine logs:

- The project builds and merges identically under Mobile; no
  script/scene breakage before first render.
- **SSAO does not exist in the Mobile renderer.** Engine warning,
  verbatim: "Screen-space ambient occlusion (SSAO) is only
  available when using the Forward+ or Compatibility renderers."
  Our High tier's SSAO (intensity 2.10) would silently do nothing
  on Mobile — a visual downgrade on exactly the tier that pays
  for it, unless baked AO carries it (now stronger, below).

## Feature evidence (Compatibility, measured by pixel count)

FX rig (`cam=fx`: GPUParticles3D magenta, Decal cyan checker,
viewmodel-pattern transparent SubViewport with orange box),
`fx-compat.png`:

| Feature | Compatibility (llvmpipe) | Mobile |
|---|---|---|
| GPUParticles3D | **Renders** — 7,224 magenta px. Contradicts the "silently render nothing" comment in effects_manager on this driver; Mali GLES3 unproven, do not rewire effects on this alone | Unmeasured (OOM) |
| Decal node | **Does not render** — 0 cyan px (known: Decals are Forward+/Mobile only). Our merged-quad decals stay correct | Unmeasured; docs say supported |
| Viewmodel SubViewport (transparent, own camera/env) | **Renders** — 33,730 orange px | Unmeasured |
| ReflectionProbe UPDATE_ONCE, box projection | Renders; arena + interior probes captured in after-shots | Unmeasured |
| SSAO | Renders (High) | **Unavailable** (engine warning above) |
| Glow | Renders (High) | Unmeasured |
| ACES + adjustment, fog, triplanar PBR | Render (all captures) | Scene built; frame unmeasured |

## Why Compatibility serves the floor

- The floor is a 2019 low-end phone (Mali-G72 / Adreno 610 class,
  Vulkan 1.0–1.1 drivers, Android 9–10). Mobile/Forward+ are
  Vulkan-only; a Vulkan-init failure on those drivers is a launch
  crash with no OpenGL fallback in the exported build — this repo
  already has that scar (BUILD 8 S9+ crash, pinned by
  `test/test_launch_renderer.gd`). GLES3 is the API those devices
  actually implement well.
- What Mobile would buy today: clustered lighting (we run 2–3
  shadowless directionals — nothing to cluster), Decal nodes (we
  already merge decal quads into existing draws), GPUParticles
  (measured working on Compatibility here), FSR scaling, MSAA
  that might not black-screen (unproven; Compatibility MSAA
  black screen is device-verified, Godot #126228).
- What Mobile would cost today: SSAO on High, the floor devices,
  and a full re-verification of probe/glow/SubViewport behaviour
  on real Mali/Adreno Vulkan drivers we do not have in hand.
- ETC2/ASTC import, ACES grade, fog, probes and the baked
  lighting below all work on Compatibility at every tier; Low
  (the floor tier) loses nothing it currently has.

## Switch criteria (revisit when ALL hold)

1. Device floor rises to reliable Vulkan 1.1+ — e.g. minimum
   supported GPU Adreno 640 / Mali-G76 class or newer, Android
   11+, backed by install/device stats, not hope.
2. A real floor device in hand runs the Mobile build: launch,
   viewmodel SubViewport, probes, glow, MSAA on/off, 30 min
   thermal soak — no black screen, no driver crash.
3. SSAO loss is covered: baked AO (below) judged sufficient at
   High, or a Mobile-compatible AO replacement measured.
4. A feature we actually need requires it (many dynamic lights,
   decal-heavy maps, particles at a scale CPU quads cannot do) —
   renderer switch follows a gameplay need, not a checklist.

## LightmapGI feasibility: not now, honestly

- No UV2 anywhere: materials are triplanar world-UV PBR; map
  meshes are merged procedural/CC0 geometry with no authored or
  unwrapped UV2. LightmapGI needs UV2 on every static mesh.
- The bake needs a RenderingDevice renderer (Forward+/Mobile in
  the editor); Compatibility can render LightmapGI data but
  cannot bake it.
- Merged-per-material draws would need one UV2 atlas across the
  whole merged mesh at usable texel density — a re-authoring
  project (Blender UV2 per prop, atlas packing, rebake per layout
  change), not a settings flip.
- If maps ever become authored Blender scenes with UV2, LightmapGI
  becomes the right upgrade and the vertex bake below is the
  fallback it replaces.

## Implemented instead: vertex bake + interior probe

**Layout-aware baked vertex AO/GI tint**
(`GraphicsAAA.make_occluder_grid` / `baked_vertex_tint`, applied
in `ArenaNeon._merge_static` into the existing tint-bake vertex
colours — zero extra draws, zero per-frame cost, works on Low):

- Overhead occlusion: verts under roof/awning/tunnel-roof/stacked
  load lose sky+sun (vertex colour is albedo, so it scales the
  shadowless sun term — the hall stops lighting like the apron).
- Neighbour occlusion: vertical faces near a taller block lose
  sky on that side. Ground verts take overhead only (footprint
  mesh already owns floor shadows); paint markings excluded.
- Warm bounce tint as occlusion rises; occlusion capped at 0.62
  for enemy readability. Perimeter/cladding/roof boxes subdivided
  (~6 m perimeter cells, 2–3 m cladding/roof) so the bake has
  verts along long walls — a 57 m corner-only box interpolated
  white across the hall interior. Map1 measured 114,954 tris /
  13 meshes after (budget <115k, test_visual_depth_dec22).
- Build-time cost: grid 1 ms; 60k worst-case in-map verts 1.8 s
  on this contended VM CPU (real merged tint verts are fewer and
  many miss the grid). Measure on device; cache by position is
  the optimisation if map load time complains.

**Dry Dock interior ReflectionProbe** (`interior_probe` in the
Dry Dock def, same volume as the hall reverb zone: centre
(0, 2.2, −13.25), size 41.6×4.4×9.5, intensity 1.0, UPDATE_ONCE,
box projection, tier-hidden on Low with the arena probe). The
arena probe captures sky; interior ambient/reflections now
capture the hall. It does not stop diffuse sun leak — that is
the vertex bake's job; probe = ambient/reflection colour.

## Before/after (same camera, High, llvmpipe — viewed)

Region means (RGB), `out/renderer-decision/`:

| Frame | Before | After |
|---|---|---|
| Hall mean | 134,122,108 | 92,81,68 |
| Hall left wall | 204,180,159 | 161,132,105 |
| Hall centre cover | 108,89,71 | 62,46,31 |
| Hall floor left | 216,211,208 | 206,202,199 |
| Halldoor mean | 112,107,99 | 77,70,61 |
| Yard mean | 126,120,113 | 126,120,113 (no outdoor regression) |
| Hall Low mean | — | 102,91,80 (bake carries Low; probes hidden) |

Honest score vs the Warzone/CODM bar: hall interior **4/10 →
6/10**. It now reads as a roofed warehouse (dark warm interior,
strips pop, doorway gradient) instead of an outdoor-lit shed.
Not 8/10: the hall floor still blows out (206 — sun specular
streak on the ground material; albedo bake cannot cut dielectric
specular), paint markings inside stay bright (excluded from the
bake), vertex-resolution banding on long walls, no light shafts
or volumetric anything. Yard unchanged at its prior ~6.5/10 —
this pass was interior/bake, not a yard relight.

Remaining, named: ground specular blowout indoors (material
retune, affects outdoors — separate call), paint-group bake,
alley awning zone has no probe (semi-outdoor; bake covers it),
Mobile frame still uncaptured (needs a Vulkan device/VM with
memory headroom), GPUParticles on real Mali unproven.

## Tests

`test/test_baked_lighting_dec22.gd` — 8/8 GUT tests pass
(occlusion terms, own-block exclusion, ground overhead-only,
interior probe presence/tiering, yard single-probe).
Reproduce captures:
`godot --path . --rendering-method gl_compatibility
tools/renderer_bake_capture.tscn -- out=<name> map=0|1
cam=yard|hall|halldoor|fx level=0|1|2` under xvfb.
