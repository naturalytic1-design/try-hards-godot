---
name: godot-directionallight3d
description: >
  DirectionalLight3D in Godot 4: the sun light — infinite parallel rays where
  only rotation matters. Inspector settings (Color, Energy, Indirect Energy,
  Volumetric Fog Energy), Angular Distance for soft realistic shadows, Sky Mode
  with WorldEnvironment, PSSM shadow maps (Blend Splits, Max Distance, Fade
  Start), and performance tuning (Directional Shadow Size, Filter Quality).
  Use when setting up or fixing the sun light and shadows in a Godot 4 scene,
  including the Try Hards map lighting.
---

# DirectionalLight3D in Godot 4

Source: structured brief pasted by Patrick 2026-12-08 02:50 WAT (no video link
given). Teaches an AI how to use a DirectionalLight3D node in Godot 4.

## 1. Fundamental Concept (0:00–0:44)

- **Definition:** It is the primary node for simulating infinite, parallel light
  rays. Think of it as a representation of a distant light source, like the sun.
- **Spatial Property:** Emphasize that its position does not matter. Only the
  node's rotation dictates where the light hits.
- **Efficiency:** Because all rays are parallel, calculating this light is
  computationally cheaper than other types.

## 2. Inspector Settings (0:48–1:45)

- **Basic Properties:** `Color` and `Energy` (brightness) are the starting points.
- **Advanced Illumination:**
  - `Indirect Energy`: Controls how light bounces off surfaces, useful when
    using global illumination like SDFGI.
  - `Volumetric Fog Energy`: Dictates how intense the interaction is between
    the light and the scene's fog settings.

## 3. Light Realism (1:46–2:06)

- **Angular Distance:** Explain that this defines the "angular size" of the
  light. Setting this (e.g., 0.5 for the sun) makes shadows softer and more
  realistic rather than sharp and artificial.

## 4. Sky & Shadows (2:11–3:36)

- **WorldEnvironment Integration:** By using `Sky Mode`, the light connects to
  the environment, allowing it to act as the "sun" in the sky shader.
- **PSSM (Parallel Split Shadow Maps):** This technique splits shadow rendering
  based on camera distance to balance performance and quality. Important
  parameters include:
  - `Blend Splits`: Smooths the transitions between shadow maps.
  - `Max Distance`: Sets how far shadows reach.
  - `Fade Start`: Determines where shadows start disappearing.

## 5. Performance Tuning (3:37–4:25)

- **Project Settings:** For fine-tuning, go to Rendering > Lights and Shadows.
- Adjust `Directional Shadow Size` (resolution) and `Filter Quality`.
- **Trade-off:** Remind the AI that higher shadow quality always comes at a
  performance cost.

## Notes for Try Hards

- Our project renders on `gl_compatibility` (the only renderer that runs on
  the S9+). On Compatibility there is no SDFGI, so `Indirect Energy` does
  nothing for us — do not tune it expecting bounced light. Volumetric fog is
  also limited there; keep fog cheap or off on mobile.
- Current shadow sizes in the project: directional shadow size 2048 desktop /
  1024 mobile. Shadow size is a live lever for the S9+ heat problem (smaller
  shadows = less GPU work), alongside the FPS cap and resolution scaling.
- Angular Distance 0.5 for the sun is a good starting point for the map's
  outdoor light; verify the shadow softness on the emulator stills, not by the
  number alone.
