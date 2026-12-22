# Credits — third-party assets and code in Try Hards

Provenance and licence terms for each item are recorded in `SOURCES.md`.
Audio credits are also listed in `audio/README.md`.

## Viewmodel arms and weapons

- **First Person Arms** by **DJMaesen** (https://sketchfab.com/bumstrum),
  CC-BY-4.0 — https://sketchfab.com/3d-models/first-person-arms-e3c42c05b22944e5839deb8e003f0987
  (`assets/viewmodel/first-person-arms.glb`, viewmodel arms).
- **AK74U animated viewmodel** (`assets/viewmodel/ak74u-viewmodel.glb`):
  "AK74U | FREE ANIMATION" composite by **BURNER** (@Alexander_Ovelar),
  CC Attribution — https://sketchfab.com/3d-models/ak74u-free-animation-2ab66220c48b465e9501067667965569;
  gun model "Krinkov - AKS-74u" by **N-GONE** (@fdfxd2), CC Attribution —
  https://sketchfab.com/3d-models/krinkov-aks-74u-9f88c016b5524e36850e1961a249dbf1;
  arms "FREE ARMS AND HANDS RIG" by **BURNER** (@Alexander_Ovelar) —
  https://sketchfab.com/3d-models/free-arms-and-hands-rig-b7b5691030b44a74ad11ac191771ac02
- **Delta CAR-15** by **Hung Do (hungdo)** (https://sketchfab.com/hungdo),
  CC-BY-4.0 — https://sketchfab.com/3d-models/delta-car-15-10eed9cddc1e49c490e5c0b55426af3f
  (shipped as the part-split derivative `assets/weapons/car15-fpv.glb`).
- **MP5A5** — "MP5 Submachine Gun" by **Rotuma**, CC BY 4.0 —
  https://sketchfab.com/3d-models/mp5-submachine-gun-a73b61932a0e4eecb5db5c63c158aa24
  (`assets/weapons/mp5a5.glb`, MP5 viewmodel and third-person hold).
- **Madson D9** by **DJMaesen** (https://sketchfab.com/bumstrum),
  CC-BY-4.0 — https://sketchfab.com/3d-models/madson-d9-9fb9416c995949d68115ba7298a668ee
  (`assets/weapons/madson-d9.glb`, Glock viewmodel).
- **Colt 1911** by **Hung Do (hungdo)** (https://sketchfab.com/hungdo),
  CC-BY-4.0 — https://sketchfab.com/3d-models/colt-1911-e9c4fa703b6f4b388d84068c417da642
  (`assets/weapons/colt-1911.glb`, 1911 viewmodel).
- **Mega AK wood-stock rifle** from the 3dassets.dev Mega Weapon Pack,
  CC0 (`assets/weapons/mega-ak-wood-stock-rifle.glb`, AK viewmodel).
- **Mega pump / mag / semi shotguns** from the same pack, CC0
  (`assets/weapons/mega-pump-shotgun.glb`, `mega-mag-shotgun.glb`,
  `mega-semi-shotgun.glb`; low-poly bake-first derivatives under
  5k triangles, black finish, moving pump/magazine/bolt parts split
  by `tools/process_mega_shotguns.py`).
- **Mega GPMG / bullpup SMG / classic SMG / folding-stock SMG** from
  the 3dassets.dev Mega Weapon Pack, CC0
  (`assets/weapons/gpmg.glb`, `bullpup-smg.glb`, `classic-smg.glb`,
  `folding-smg.glb`; under-5k bake-first FPV viewmodels).
- **Rifle** by **Quaternius**, CC0
  (`assets/weapons/rifle-quaternius-zombie.glb`, third-person rifle prop).

## Character and animation

- **Special Forces Soldier** by **Mint**, CC0 1.0 —
  https://mint.gg/free-3d-models/special-forces-soldier (default
  outfit third-person operator body, decimated + skinned to the UAL
  rig in `assets/characters/operator-cc0/operator_body.glb`).
- **Backpack (FPS Guns and Shooting Range)** from **3DAssets.dev**,
  CC0 1.0 —
  https://3dassets.dev/assets/fps-weapon-set-and-firing-range-backpack-cfdca16b
  (operator backpack, fitted into the same body file).
- **Universal Animation Library 1 and 2 (Standard)** by **Quaternius**,
  CC0 1.0 — character rig (`assets/characters/character-ual-standard.glb`)
  and locomotion/action clips in `assets/characters/shared_ual_libraries.res`.
- **Cinevva Animation Library** clips (Quaternius Universal Animation
  Library origin), CC0 — https://app.cinevva.com/tools/animations
  (retargeted clips in the shared animation libraries; rig file
  `assets/characters/character-cinevva-wz-adjusted.glb` with
  `assets/characters/weapon_library.res`).
- **Mixamo** character and weapon/locomotion clips — royalty-free for
  commercial use in a shipped game, no attribution required; raw asset
  files are not redistributed (retargeted clips ship inside the game
  build only, in the shared animation libraries).
- **Human Soldier Animations FREE** by **Kevin Iglesias** — royalty-free
  for commercial use, attribution appreciated (retargeted third-person
  rifle clips in the shared animation libraries).
- **Basic Shooter Pack (Mixamo)** — royalty-free for commercial use in a
  shipped game; raw asset files are not redistributed (retargeted
  third-person rifle clips in the shared animation libraries).

## Map and environment

- **Shipping Container 6 m** by **3dassets.dev**, CC0 1.0 —
  https://3dassets.dev/assets/fps-survival-forest-outpost-shipping-container-9486906f
  (decimated derivatives `assets/props/container-6m.glb` /
  `container-6m-far.glb`; every yard container).

- **Poly Haven** map PBR textures, CC0 1.0 (512 px derivatives in
  `assets/textures/polyhaven/`): Rusty Painted Metal by Amal Kumar
  (https://polyhaven.com/a/rusty_painted_metal, containers/barrels),
  Weathered Planks (https://polyhaven.com/a/weathered_planks, crates),
  Asphalt 03 (https://polyhaven.com/a/asphalt_03, legacy ground),
  Road Damaged by Dimitrios Savva (https://polyhaven.com/a/road_damaged,
  arena ground base, 1K diff/normal + 512 rough) and Asphalt 07
  by Charlotte Baglioni (https://polyhaven.com/a/asphalt_07,
  arena ground detail layer, 512 normal),
  Concrete Wall 008 (https://polyhaven.com/a/concrete_wall_008,
  barriers/perimeter), Metal Plate (https://polyhaven.com/a/metal_plate,
  diamond plate), and Clean Asphalt by Dimitrios Savva
  (https://polyhaven.com/a/clean_asphalt, street texture).
  Desaturated derivatives of the container/asphalt diffs
  (`assets/textures/container_desat_512.jpg`,
  `assets/textures/asphalt_desat_512.jpg`) are the same CC0 sources.
  Weathered concrete (`assets/textures/concrete_weathered_512.jpg`
  + normal) is a derivative of Road Damaged (same CC0 source),
  generated by `tools/make_concrete_weathered.py` — the Concrete
  Wall 008 diff measured as a flat sheet (luminance std 0.008).
  Container Side by Dimitrios Savva
  (https://polyhaven.com/a/container_side, real corrugated
  container panel; 512 diff/normal/rough in
  `assets/textures/polyhaven/container_side_*_512.jpg`).
  Container livery albedo (`assets/textures/container_livery_512.jpg`)
  and wet ground (`assets/textures/ground_wet_diff_1k.jpg` +
  `ground_wet_rough_512.jpg`, Clean Asphalt aggregate blended
  with Road Damaged cracks) are derivatives of those CC0 sets,
  generated by `tools/make_container_livery.py`.
  Container panel atlas (`assets/textures/container_atlas_1k.jpg`
  + normal/roughness) is a derivative of the same CC0 Container
  Side set with original TRYHARDS fleet lettering (Barlow
  Condensed, OFL), generated by `tools/make_container_atlas.py`.
- **Yard signage atlas** (`assets/textures/signage_atlas.png`):
  original artwork generated in-repo by
  `tools/make_signage_atlas.py` with Barlow Condensed (OFL, see
  `fonts/BarlowCondensed-OFL.txt`). No external signage art.
- **Sky HDRI**: "Kloofendal 48d Partly Cloudy (Pure Sky)" by Greg Zaal
  (Poly Haven), CC0 1.0 —
  https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky
  (`assets/sky/kloofendal_puresky_1k.exr`).
- **Iron Rift: Onslaught** dressing props (sandbags and jersey barrier,
  `assets/iron-rift/models/`) — AI-generated (Tripo) assets from the
  supplied Iron Rift package, used as outside-the-walls dressing only;
  environment textures in that package are Poly Haven CC0.
- **KayKit City Builder Bits 1.0** by KayKit, CC0 1.0
  (`assets/props/kaykit-city-builder-bits/`, town buildings and road tile
  in `scripts/arena_pvp.gd`).
- **Zombie Quarantine Streets** (3DAssets.dev), CC0 1.0
  (`assets/props/zombie-quarantine-streets/`, military cover props in
  `scripts/arena_pvp.gd`; supply crates, fuel drums, sandbag walls,
  diesel generators, cable reels and stacked road plates as edge
  dressing on both played maps in `scripts/arena_neon.gd`).
- **"FPS MAP PVP, PVE GAME NEON"** by **neosearch**, CC-BY 4.0 —
  https://skfb.ly/pAKqt (`assets/maps/fps_map_pvp_pve_game_neon.glb`,
  included in the build preload in `scripts/boot_loader.gd`).

## Audio

- **The Free Firearm Sound Library** by Ben Jaszczak, Brian Nelson,
  Kevin Heras and Matthew Nanney, CC0 1.0 —
  https://opengameart.org/content/the-free-firearm-sound-library
  (per-gun gunshot recordings).
- **Kenney** Impact Sounds and Interface Sounds (kenney.nl), CC0 1.0
  (footsteps, foley, hit feedback, UI sounds, reload layers).
- Announcer motifs, suppressed shot, UI denied buzz and the
  metal/dirt/sand footstep pairs are original procedural synthesis
  generated in this repo (`scripts/audio_manager.gd`,
  `tools/gen_footstep_synth.py`) — no third-party recording.
- **Mixkit** sound effects under the Mixkit Sound Effects Free License,
  no attribution required — https://mixkit.co/license/ (base shot,
  footsteps, reload, hitmarker, UI click, match stingers, ambient drone;
  per-file record in `audio/README.md`).

## UI and font

- **JetBrains Mono** (`fonts/JetBrainsMono-Bold.ttf`), SIL Open Font
  License 1.1 — Copyright 2020 The JetBrains Mono Project Authors
  (https://github.com/JetBrains/JetBrainsMono); licence text in
  `fonts/OFL.txt`.
- HUD and menu icons in `assets/ui/icons/` are drawn for this game; no
  external icon set is used.

## Code

- **Call of Duty Movement in Godot 4** by **TheHyper-Dev**, MIT
  (Copyright (c) 2024 TheHyper-Dev) —
  https://github.com/TheHyper-Dev/Call-of-Duty-Movement-in-Godot-4
  (movement core mechanism in `scripts/player_movement.gd`; full MIT
  notice in that file).
- **godot_updated_fps_controller** by **Garbaj**, MIT
  (Copyright (c) 2021 Garbaj) —
  https://github.com/GarbajYT/godot_updated_fps_controller
  (floor-snap and look handling in `scripts/player_movement.gd`).
- **COBRA FPS Feelkit**, MIT — `Feel_Arcade.tres` feel numbers in
  `resources/feel_arcade.tres` (see `scripts/feel_preset.gd`).
- **Godot-simple-FPS-weapon-system** by **Jeh3no**, MIT — weapon resource
  layout and two-phase recoil pattern (see `scripts/weapon_resource.gd`
  and `scripts/viewmodel.gd`).
- **godot-4-FPS-arms** by **gdquest-demos**, code MIT — SubViewport
  viewmodel structure and sway pattern in `scripts/viewmodel.gd`
  (its art is not used).
- **GodotFPS-Template** by **Bukkbeek**, MIT — ADS FOV and hip/ADS
  position values in `scripts/viewmodel.gd`.
