# Sources — shipped assets, provenance and licences

This file records where the assets and code that ship in Try Hards came
from and the licence terms that apply to them. Attribution is collected
in `CREDITS.md`; audio detail is in `audio/README.md`.

## Viewmodel arms and weapons

- **First Person Arms** (`assets/viewmodel/first-person-arms.glb`) by
  **DJMaesen** (https://sketchfab.com/bumstrum), licence **CC-BY-4.0**,
  source https://sketchfab.com/3d-models/first-person-arms-e3c42c05b22944e5839deb8e003f0987.
  Viewmodel arms in `scripts/fpv_bs_rig.gd`: SkeletonIK3D arms to the
  grip/handguard markers, gun part kit on the wrist attachment.
- **AK74U animated viewmodel** (`assets/viewmodel/ak74u-viewmodel.glb`,
  loaded by `scripts/viewmodel.gd` and `scripts/cod_vm_variant.gd`):
  "AK74U | FREE ANIMATION" composite by **BURNER** (@Alexander_Ovelar),
  CC Attribution, https://sketchfab.com/3d-models/ak74u-free-animation-2ab66220c48b465e9501067667965569;
  gun model "Krinkov - AKS-74u" by **N-GONE** (@fdfxd2), CC Attribution,
  https://sketchfab.com/3d-models/krinkov-aks-74u-9f88c016b5524e36850e1961a249dbf1;
  arms "FREE ARMS AND HANDS RIG" by **BURNER** (@Alexander_Ovelar),
  https://sketchfab.com/3d-models/free-arms-and-hands-rig-b7b5691030b44a74ad11ac191771ac02.
- **Delta CAR-15** by **Hung Do (hungdo)**, licence **CC-BY-4.0**, source
  https://sketchfab.com/3d-models/delta-car-15-10eed9cddc1e49c490e5c0b55426af3f
  (author, licence and source embedded in the GLB extras). Shipped as
  `assets/weapons/car15-fpv.glb`: decimated and split into part rigs
  (magazine/trigger/charge/receiver), normalised to metres with the grip
  at the origin and muzzle at -Z.
- **MP5A5** (`assets/weapons/mp5a5.glb`) — "MP5 Submachine Gun" by
  **Rotuma**, licence **CC BY 4.0**, source
  https://sketchfab.com/3d-models/mp5-submachine-gun-a73b61932a0e4eecb5db5c63c158aa24.
  Bundled first-person arms stripped; converted in Blender and graded
  gunmetal. MP5 viewmodel in `scripts/fpv_bs_rig.gd` and third-person
  hold in `scripts/tps_weapon_hold.gd`.
- **Madson D9** (`assets/weapons/madson-d9.glb`) by **DJMaesen**
  (https://sketchfab.com/bumstrum), licence **CC-BY-4.0**, source
  https://sketchfab.com/3d-models/madson-d9-9fb9416c995949d68115ba7298a668ee
  (embedded in the GLB extras). Glock viewmodel; the file's second
  identical copy is hidden at build and the magazine part is rigged for
  reload.
- **Colt 1911** (`assets/weapons/colt-1911.glb`) by **Hung Do (hungdo)**,
  licence **CC-BY-4.0**, source
  https://sketchfab.com/3d-models/colt-1911-e9c4fa703b6f4b388d84068c417da642
  (embedded in the GLB extras). Material converted from
  KHR_materials_pbrSpecularGlossiness to pbrMetallicRoughness for Godot;
  geometry and textures unchanged. 1911 viewmodel.
- **Mega AK wood-stock rifle**
  (`assets/weapons/mega-ak-wood-stock-rifle.glb`) from the 3dassets.dev
  Mega Weapon Pack, licence **CC0**. Blender re-export of the pack model
  (the pack GLB's KHR_mesh_quantization is not accepted by Godot's
  importer), with named charge/magazine pivots. AK viewmodel.
- **Mega shotguns** (`assets/weapons/mega-pump-shotgun.glb`,
  `mega-mag-shotgun.glb`, `mega-semi-shotgun.glb`) from the same
  3dassets.dev Mega Weapon Pack, licence **CC0**. Bake-first
  low-poly derivatives (4,707-4,828 triangles, detail in 1024
  baked albedo/normal/roughness atlases), black finish; pump
  forend / box magazine / bolt handle split into named moving
  parts and marker nodes added by
  `tools/process_mega_shotguns.py`. Shotgun viewmodels.
- **Mega GPMG / bullpup SMG / classic SMG / folding-stock SMG**
  (`assets/weapons/gpmg.glb`, `bullpup-smg.glb`, `classic-smg.glb`,
  `folding-smg.glb`) from the 3dassets.dev Mega Weapon Pack, licence
  **CC0**. Under-5k bake-first reduction (4,713-4,718 tris, 2048
  bake atlas downscaled to 1024 on export, metal/olive materials
  darkened to black per Patrick 2026-12-21, walnut/ember accents
  kept), loose-part split in Blender so Magazine/ChargingHandle
  are named movable parts for the reload OneShots.
- **Quaternius rifle** (`assets/weapons/rifle-quaternius-zombie.glb`,
  plus its extracted atlas texture `rifle-quaternius-zombie_0.png`),
  licence **CC0** (Quaternius zombie-apocalypse kit, via
  https://app.cinevva.com/game-assets/free-3d-weapon-models; original
  pack https://quaternius.itch.io/50-lowpoly-guns). Third-person rifle
  prop in `scripts/character_animation.gd`, scaled 0.5 to 0.91 m with
  the muzzle rotated to -Z.
- Gun tuning, attachment and perk numbers (`scripts/weapon_tuning.gd`,
  `scripts/attachment_defs.gd`, `scripts/perk_defs.gd`,
  `resources/guns/`) are this game's own tuning
  data. Impact decals, shell casings, projectile visuals and the
  dry-fire click are generated in code
  (`scripts/effects_manager.gd`, `scripts/audio_manager.gd`).

## Character rig and animation clips

- **Special Forces Soldier** by **Mint**, licence **CC0 1.0 Universal**
  (commercial use, modification and redistribution, no attribution
  required), source https://mint.gg/free-3d-models/special-forces-soldier.
  As published: static 19,148-triangle GLB, no rig, 3 embedded
  textures. Shipped derivative `assets/characters/operator-cc0/operator_body.glb`
  (build: `tools/build_operator_cc0.py`): 6,400-triangle body,
  512 px diffuse/normal, UAL-mannequin weight transfer, A-pose bind
  on the UAL 65-bone skeleton, OwnLegs subset mesh.
- **Backpack (FPS Guns and Shooting Range)** from **3DAssets.dev**,
  licence **CC0 1.0 Universal**, source
  https://3dassets.dev/assets/fps-weapon-set-and-firing-range-backpack-cfdca16b.
  1,008 triangles, fitted and spine-skinned into the operator body
  file above. Whole visible operator: 7,420 triangles.
- **Universal Animation Library 1 (Standard)** by **Quaternius**, licence
  **CC0 1.0**. Shipped rig: `assets/characters/character-ual-standard.glb`
  (65-joint skeleton). Base locomotion and pistol clips.
- **Universal Animation Library 2 (Standard)** by **Quaternius**, licence
  **CC0 1.0**, same 65-joint skeleton. Slide sequence, climb/mantle,
  lying/get-up, ninja jump, knockback and melee clips. UAL1 and UAL2
  clips are merged into `assets/characters/shared_ual_libraries.res`
  (with baked derived libraries in
  `assets/characters/derived/derived_shared_libraries.res`), loaded via
  `scripts/shared_anim_libraries.gd`.
- **Cinevva Animation Library** — https://app.cinevva.com/tools/animations,
  licence **CC0**; the clips originate from the Quaternius Universal
  Animation Library. Retargeted rifle/climb/dive and locomotion clips
  ship in the shared animation libraries. The Cinevva-rig file
  `assets/characters/character-cinevva-wz-adjusted.glb` and
  `assets/characters/weapon_library.res` are used by the viewmodel arms
  rig in `scripts/viewmodel_arms.gd`.
- **Mixamo** character and clips (weapon set, strafe/mantle/dive and
  transition clips retargeted onto the UAL rig): free for commercial use
  in a shipped game with no attribution required, and the raw asset
  files must not be redistributed — retargeted clips ship only inside
  the game build, never as a standalone asset pack.
- **Human Soldier Animations FREE** by **Kevin Iglesias**: royalty-free
  for commercial use, attribution appreciated. Third-person rifle
  aim/shoot/reload, military idle and run/strafe clips retargeted onto
  the UAL rig in the shared animation libraries; the source GLB stays
  out of the build (`assets/characters/kevin-soldier/`, `.gdignore`).
- **Basic Shooter Pack (Mixamo)**: royalty-free for commercial use in
  finished games; raw assets must not be redistributed. Third-person
  rifle locomotion, aiming idle, fire, grenade toss and hit-reaction
  clips retargeted onto the UAL rig in the shared animation libraries;
  source files stay out of the build
  (`assets/characters/basic-shooter/`, `.gdignore`).
- Modular outfit slots are split at runtime by dominant bone weight
  from the CC0 UAL mannequin; outfit materials in `resources/outfits/`
  are original data.

## Map and environment

The played map (`scripts/arena_neon.gd`) is original procedural geometry
— container yard layout, collision and navmesh generated in code — with
the following third-party textures and dressing:

- **Poly Haven PBR textures**, licence **CC0 1.0**, 512 px derivatives
  in `assets/textures/polyhaven/` (albedo/normal/roughness per set):
  Rusty Painted Metal by Amal Kumar
  (https://polyhaven.com/a/rusty_painted_metal, containers/barrels,
  desaturated derivative tinted per container), Weathered Planks
  (https://polyhaven.com/a/weathered_planks, crates), Asphalt 03
  (https://polyhaven.com/a/asphalt_03, legacy ground), Road Damaged
  by Dimitrios Savva (https://polyhaven.com/a/road_damaged, arena ground
  base: 1K diff/normal, 512 rough + scaled detail mask), Asphalt 07
  by Charlotte Baglioni (https://polyhaven.com/a/asphalt_07, arena
  ground detail: 512 normal), Concrete Wall 008
  (https://polyhaven.com/a/concrete_wall_008, barriers/perimeter),
  Metal Plate (https://polyhaven.com/a/metal_plate, diamond plate).
- **Shipping Container 6 m** (FPS Survival Forest Outpost kit) by
  3dassets.dev, licence **CC0 1.0 Universal**
  (https://3dassets.dev/assets/fps-survival-forest-outpost-shipping-container-9486906f;
  licence verified on the asset page 2026-12-21). Source vendored at
  `assets/props/source/shipping-container-6m-3dassets-cc0.glb`
  (11,696 tris); shipped derivatives `assets/props/container-6m.glb`
  (~800 tris) and `container-6m-far.glb` (~330 tris) are decimated,
  panel/hardware-split and vertex-coloured by
  `tools/build_container_model.py` (Blender). Every layout/backdrop
  container in the yard is this model, tinted per instance.
- **Sky HDRI**: "Kloofendal Overcast (Pure Sky)" by Greg Zaal
  (Poly Haven), licence **CC0 1.0**,
  https://polyhaven.com/a/kloofendal_overcast_puresky; 1K,
  converted HDR to EXR
  (`assets/sky/kloofendal_overcast_puresky_1k.exr`), loaded in
  `scripts/graphics_aaa.gd` (replaced the partly-cloudy sky
  2026-12-22; pale overcast reference grade in
  `shaders/late_afternoon_sky.gdshader`).
- **Yard props/structures** (`assets/props/yard-dec22/*.glb`,
  atlas `assets/textures/yard_props_atlas_1k.jpg`, generator
  `tools/build_yard_assets.py`): Poly Haven CC0 1.0 models
  barrel_03 (Serhii Khromov, https://polyhaven.com/a/barrel_03),
  Barrel_01 (Jorge Camacho, https://polyhaven.com/a/Barrel_01),
  cement_bag (PierreB3D, https://polyhaven.com/a/cement_bag),
  old_tyre (MP, https://polyhaven.com/a/old_tyre) and trashbag
  (Benny Weimer, https://polyhaven.com/a/trashbag), decimated to
  300-600 tris with diffuse UVs remapped into one 1024 atlas;
  Lucian Pavel slat crate, CC0
  (https://opengameart.org/content/cc0-crates-wooden-pallet),
  700 tris; **James White pallets, CC-BY 2.0**
  (https://opengameart.org/content/pallets — page states CC0 but
  the bundled `License Information.txt` states CC-BY 2.0; treated
  as CC-BY, credit in CREDITS.md), 240 tris. Structures from
  3DAssets.dev Shipyard and Dry Dock pack, licence **CC0 1.0**
  (manifests state AI-generated geometry): dock gantry crane
  1,148 tris, floodlight mast decimated 1,032->747, scaffold run
  392, staging tower decimated 1,060->798; flat colours remapped
  onto existing PBR families at runtime. Rejected after licence
  check: Yughues barrels (CC0 page vs CC BY-SA readme conflict).

- **Iron Rift: Onslaught dressing props**
  (`assets/iron-rift/models/sandbags.glb`,
  `assets/iron-rift/models/jersey_barrier.glb`; placement retired
  2026-12-22 to fund the yard-assets budget, assets banked): from the supplied Iron Rift
  package; models AI-generated (Tripo), package environment textures
  Poly Haven CC0 per the package README. Dressing only — no Iron Rift
  code or systems are used.

Additional map assets referenced by `scripts/arena_pvp.gd`:

- **KayKit City Builder Bits 1.0** by KayKit, licence **CC0 1.0**
  (`assets/props/kaykit-city-builder-bits/`, glTF + `.bin` + shared
  `citybits_texture.png` atlas; licence text in that folder). Town
  buildings and road crossing tile, loaded at runtime via `GLTFDocument`.
- **Zombie Quarantine Streets** (3DAssets.dev), licence **CC0 1.0**
  (`assets/props/zombie-quarantine-streets/`). Military cover props:
  checkpoint gate, guard booth, searchlight tower, sandbag wall, jersey
  barrier, container barricade, overturned bus, burned car. Conversion
  note in that folder's README (the `KHR_mesh_quantization` entry is
  dropped from `extensionsRequired` for Godot; geometry and materials
  unchanged).
- **Poly Haven Clean Asphalt 1K** (`clean_asphalt`, by Dimitrios Savva),
  licence **CC0 1.0**, https://polyhaven.com/a/clean_asphalt
  (`assets/textures/polyhaven/clean_asphalt_diff_1k.jpg`, street texture).
- **"FPS MAP PVP, PVE GAME NEON"** by **neosearch**, licence
  **CC-BY 4.0**, https://skfb.ly/pAKqt
  (`assets/maps/fps_map_pvp_pve_game_neon.glb`), included in the build
  preload in `scripts/boot_loader.gd` and `scripts/resource_packs.gd`.

## Audio

Per-file provenance, licence terms and conversion notes are in
`audio/README.md`. Summary:

- **Mixkit** sound effects (base shot, footsteps, reload, UI
  click, match stingers, ambient drone) under the **Mixkit Sound
  Effects Free License** (https://mixkit.co/license/): free for
  commercial use including video games, no attribution required; the
  sounds must not be redistributed on their own or registered with a
  rights-management service. Shipping them inside the game build is the
  permitted use.
- **The Free Firearm Sound Library** by Ben Jaszczak, Brian Nelson,
  Kevin Heras and Matthew Nanney, licence **CC0 1.0**,
  https://opengameart.org/content/the-free-firearm-sound-library —
  per-gun gunshot recordings (`fire_ak47`, `fire_colt1911`,
  `fire_glock`, `fire_mp5`, each with a low-passed `_far` variant).
- **Kenney** Impact Sounds and Interface Sounds (kenney.nl), licence
  **CC0 1.0** — surface footsteps, slide/land/mantle foley, hit and
  damage feedback, casing, dry-fire, kill/UI confirm, UI select/back,
  and the layered per-gun reload sequences.
- **qubodup** (Iwan Gabovitch) *Impact* and *Punch* packs
  (OpenGameArt), licence **CC0 1.0** — meat/flesh, punch, wood and
  metal layers in the character hit / head / armour / plate-break
  composites (2026-12-22, detail in `audio/README.md`).
- Bullet-impact and ricochet sounds are original layered synthesis; no
  third-party recording.

## UI and font

- **JetBrains Mono** (`fonts/JetBrainsMono-Bold.ttf`), **SIL Open Font
  License 1.1**, Copyright 2020 The JetBrains Mono Project Authors
  (https://github.com/JetBrains/JetBrainsMono); full licence text in
  `fonts/OFL.txt`.
- HUD and menu icons (`assets/ui/icons/*.svg`) are drawn for this game
  as white silhouettes on transparency; no external icon set or ripped
  game art is used. The loading-screen background
  (`assets/ui/loading_bg.jpg`) is a render of this game's own arena.

## Code

Third-party code and numbers that ship in the game, with the licence
notice kept in the file named:

- **Call of Duty Movement in Godot 4** by **TheHyper-Dev**, **MIT**
  (Copyright (c) 2024 TheHyper-Dev),
  https://github.com/TheHyper-Dev/Call-of-Duty-Movement-in-Godot-4 —
  movement core mechanism (Quake-style ground friction and projected
  acceleration, sprint/tac/air accel multipliers, tac-sprint stamina)
  ported from C# to GDScript in `scripts/player_movement.gd`; full MIT
  notice in that file's header. Movement speeds are this game's own
  tuning.
- **godot_updated_fps_controller** by **Garbaj**, **MIT**
  (Copyright (c) 2021 Garbaj),
  https://github.com/GarbajYT/godot_updated_fps_controller — floor-snap
  and look handling adapted in `scripts/player_movement.gd`.
- **COBRA FPS Feelkit**, **MIT** — `Feel_Arcade.tres` feel numbers
  (FOV, sensitivity, recoil/shake scale, ADS lerp) in
  `resources/feel_arcade.tres`; see `scripts/feel_preset.gd`.
- **Godot-simple-FPS-weapon-system** by **Jeh3no**, **MIT** — weapon
  resource group layout (`scripts/weapon_resource.gd`) and two-phase
  procedural recoil pattern (`scripts/viewmodel.gd`).
- **godot-4-FPS-arms** by **gdquest-demos**, code **MIT** — SubViewport
  viewmodel structure and sway-from-angular-velocity pattern
  (`scripts/viewmodel.gd`); its art (CC-BY-NC-SA 4.0) is not used.
- **GodotFPS-Template** by **Bukkbeek**, **MIT** — ADS FOV 60 and
  hip/ADS position values (`scripts/viewmodel.gd`).
