# Credits — third-party assets (Try Hards, smg-hands branch)

## SMG FPS Animations (SET ASIDE 2026-12-11 — Patrick rejected its FPV: "hands twisted gun not properly holding"; replaced by the BS-architecture rig below)
- Author: **Cransh**
- License: **CC-BY-4.0**
- Source: https://sketchfab.com/3d-models/smg-fps-animations-ca37ea9148dc4fcc9cc632175d311b23
- File: `assets/viewmodel/smg-fps-animations.glb` (19,062,516 B, source `smg_fps_animations_0_ryvd.glb`)
- Use: was the viewmodel 2026-12-10/11; set aside 2026-12-11 after Patrick's FPV verdict. Code stays dormant as fallback; not built.

## First Person Arms (ACTIVE viewmodel arms — revived 2026-12-11 FPV rebuild)
- Author: **DJMaesen** (https://sketchfab.com/bumstrum)
- License: **CC-BY-4.0** (http://creativecommons.org/licenses/by/4.0/)
- Source: https://sketchfab.com/3d-models/first-person-arms-e3c42c05b22944e5839deb8e003f0987
- Title: "First Person arms"
- File: `first_person_arms.glb` (3,958,804 B)
- Use: ACTIVE since the 2026-12-11 FPV rebuild (scripts/fpv_bs_rig.gd): modular part-rig in the CoD viewmodel (2026-12-12): SkeletonIK3D arms to grip/handguard markers, gun part kit on BoneAttachment3D (R_wrist_027) + WeaponGripOffset. REVIVAL FLAG: Patrick set this rig aside 2026-12-10 for the SMG-direct path, then rejected that FPV 2026-12-11; the BS architecture needs a clean hands-child-of-forearm chain, which this rig has. File in repo: `assets/viewmodel/first-person-arms.glb`.
- ⚠️ AUTHOR DISCREPANCY — FLAG: Patrick said this rig has the SAME licence/author as the SMG animation (Cransh, CC-BY-4.0), but the file's own embedded metadata names **DJMaesen** as author, with its own Sketchfab source URL (above). The licence TYPE matches (CC-BY-4.0), so it is still cleared for use with attribution — but attribution must go to **DJMaesen, not Cransh**, unless Patrick confirms otherwise. Recorded here as the file says; do NOT silently overwrite with Cransh.

## SMG FPS Animations — see ACTIVE section above (Cransh, CC-BY-4.0).

## Colt 1911 (ACTIVE viewmodel gun — 1911 slot, per-weapon viewmodels 2026-12-12)
- Author: **Hung Do (hungdo)** — https://sketchfab.com/hungdo
- License: **CC-BY-4.0** — embedded in the GLB asset extras; confirmed by Patrick 2026-12-09. Commercial use OK provided the author is credited.
- Source: https://sketchfab.com/3d-models/colt-1911-e9c4fa703b6f4b388d84068c417da642 (embedded in the GLB; corrected 2026-12-12 — earlier note wrongly said no URL was embedded)
- File: `assets/weapons/colt-1911.glb` (4,858,700 B; source `colt_1911.glb` 4,858,928 B — material converted KHR_materials_pbrSpecularGlossiness -> pbrMetallicRoughness 2026-12-12 because Godot does not support spec-gloss; geometry/textures untouched)
- Static mesh only (no armature, no actions). 12,266 tris. Use: 1911 GunData gun viewmodel in scripts/fpv_bs_rig.gd (merged meshes — no separate magazine part).

## Madson D9 (ACTIVE viewmodel gun — Glock slot, per-weapon viewmodels 2026-12-12)
- Author: **DJMaesen** — https://sketchfab.com/bumstrum (embedded in the GLB asset extras; corrected 2026-12-12 — earlier note wrongly credited hungdo)
- License: **CC-BY-4.0** — embedded in the GLB asset extras. Commercial use OK provided the author is credited.
- Source: https://sketchfab.com/3d-models/madson-d9-9fb9416c995949d68115ba7298a668ee (embedded in the GLB)
- File: `assets/weapons/madson-d9.glb` (4,101,468 B; source `madson_d9.glb`)
- Static meshes only (no armature, no actions). One copy 2,768 tris (base, mag, slide, trigger, bullet, shell); the file contains a second identical copy, use one. Use: Glock GunData gun viewmodel in scripts/fpv_bs_rig.gd (second copy hidden at build; mag part rigged for reload).

## MP5A5 (ACTIVE viewmodel gun — MP5 slot, Patrick 2026-12-17; slot was a CAR-15 rifle, his catch)
- Author: **Rotuma** — "MP5 Submachine Gun" https://sketchfab.com/3d-models/mp5-submachine-gun-a73b61932a0e4eecb5db5c63c158aa24
- License: **CC BY 4.0**. Commercial use OK provided the author is credited.
- Source copy via cktang88/3d-fps (Patrick approved processing 2026-12-17); bundled FP arms stripped, meshopt/webp/quantized GLB converted in Blender, normal map re-wired (was base colour), gunmetal grade.
- File: `assets/weapons/mp5a5.glb` (~1.5 MB, gun 14,248 tris, 1K PBR). Use: MP5 GunData FPV (own grip pose) + TPS hold.

## Delta CAR-15 (no longer MP5 slot) (ACTIVE viewmodel gun — MP5 slot since per-weapon viewmodels 2026-12-12; FPV rebuild 2026-12-11)
- Author: **Hung Do (hungdo)** — https://sketchfab.com/hungdo
- License: **CC-BY-4.0** — embedded in the GLB asset extras; confirmed by Patrick 2026-12-09. Commercial use OK provided the author is credited.
- Source: https://sketchfab.com/3d-models/delta-car-15-10eed9cddc1e49c490e5c0b55426af3f (embedded in the GLB; corrected 2026-12-12)
- File: `assets/weapons/delta-car-15.glb` (14,943,888 B; source `delta_car-15_2_4wfd.glb`)
- Static rifle mesh only (no armature, no actions). 72,754 tris source; decimated in Blender to 21,818 tris and split into part rigs (PartMag/PartTrigger/PartCharge/PartReceiver), normalized to meters with grip at origin, muzzle -Z: `assets/weapons/car15-fpv.glb`. Still over the 8,000-tri spec budget — flagged, not hidden.

## Mega AK wood-stock rifle (ACTIVE viewmodel gun — AK slot, per-weapon viewmodels 2026-12-12)
- Source: 3dassets.dev Mega Weapon Pack, **CC0** (see SOURCES.md).
- File: `assets/weapons/mega-ak-wood-stock-rifle.glb` (Blender re-export of the pack model; 44,564 tris — over the mobile budget, flagged in SOURCES.md).
- Use: AK GunData gun viewmodel in scripts/fpv_bs_rig.gd (magazine/charge part rigs).

## SET ASIDE (do not use yet — Patrick's order)
- SMG FPS Animations rig (Cransh) — set aside 2026-12-11 by Patrick's FPV verdict (see top).

## NOT used
- AK (`fps_ak_animated.glb`) — Patrick: genuine rubbish. Do not use.
- Quaternius gun pack — stays out of the repo until hip-v3 is approved (CC0 per its page; re-verify License.txt later, then add to SOURCES.md).

## Masterpiece Arms 30 SST SMG (detailed SMG gun mesh — NOT in the game)
- "Masterpiece Arms 30 SST SMG" (https://skfb.ly/6TzPJ) by eNse7en, CC-BY 4.0.
- File: `assets/weapons/masterpiece-sst30-smg.glb` (24,143,984 B; source `masterpiece_arms_30_sst_smg_3_w8qq.glb`)
- Olive-only re-export: `assets/weapons/sst30-smg.glb` (8,786,060 B, Khronos glTF Blender I/O v4.2.57) — the olive configuration only, extracted from the full file.
- Cleared for use with attribution — no longer licence-blocked.
- Static gun meshes only (no armature, no actions). Same gun as the SMG rig's gun (SST30), far more detailed: barrel, barrel extension, bottom frame, rails, cocking handle, extractor, front/rear sights, grip pads, hammer bolt, handguard, mag, mag ejector, safety lever, side-folder stock (MDCQB-G7), top frame, trigger. Three variants (Material #454 / #457 / #460 — three finishes); 39,309 tris for all three, one variant roughly 13,000 tris. Patrick: that is enough — DO NOT decimate the SST30; the 8,000-tri gun budget does not apply to it.
- CONFIGURATION CHOSEN: **olive** — Patrick chose the olive-green finish 2026-12-09 05:41 WAT (railed vented handguard, skeleton side-folder stock, no suppressor). Black and tan are NOT to be used.
- STATUS: NOT in the game. Patrick reversed the arms-rig path 2026-12-10 — the SMG rig's OWN gun is the viewmodel gun now, and the olive SST30 is parked in the repo for a future gun. Do NOT silently replace the SMG gun with it.

## Neon PvP/PvE Map (played map — replaces ArenaPvP)
- "FPS MAP PVP, PVE GAME NEON" (https://skfb.ly/pAKqt) by neosearch, CC-BY 4.0 (http://creativecommons.org/licenses/by/4.0/).
- File: `assets/maps/fps_map_pvp_pve_game_neon.glb` (1,263,132 B, 50 meshes, 22,322 tris)
- Cleared for use with attribution — licence confirmed by Patrick 2026-12-09, no longer licence-blocked.
- Use: the played map (ArenaNeon). Static only, no armature, no actions. Ground slab 46 x 22 m, 14 big cover blocks + 10 small neon cubes, 2 materials (glossy neon blue; red emissive strips, strength 10). No image textures.

## Rifle / climb / dive body clips retargeted to UAL (ENGINE-SPEC Step 2, 2026-12-11)
- File: `assets/characters/rifle_library_ual.tres` (13 clips: rifle_ads_idle,
  rifle_ads_walk, rifle_ads_strafe, rifle_hipfire, rifle_reload, rifle_swap,
  knife_swing, grenade_throw, tac_sprint, ladder_up, ladder_down,
  ladder_idle, dive), built by `tools/retarget_weapon_ual.gd`.
- No new external asset was downloaded. Sources are clips already in this
  repo: `assets/characters/weapon_library.tres` (9 weapon clips) and
  `assets/characters/extra_library.tres` (Climb Up/Down/Idle, dive).
- Provenance/licence as already recorded in SOURCES.md ("Character rig +
  animation clips"): the Cinevva Animation Library clips are CC0
  (Quaternius Universal Animation Library origin,
  https://app.cinevva.com/tools/animations); the weapon-clip set is
  Mixamo-origin — free for commercial use in a shipped game, no
  attribution required, and must NOT be redistributed as raw asset files.
  These retargeted clips therefore ship only inside the game build, never
  as a standalone asset pack. Per-clip origin inside the merged libraries
  was not recorded when they were built; this entry does not invent one.

## GunData / effects (ENGINE-SPEC Step 3, 2026-12-11)
- No new third-party assets. Impact decals, shell casings, projectile
  visuals and the dry-fire click are original, generated in code.

## WorldModel modular slots / outfits (ENGINE-SPEC Step 4, 2026-12-11)
- No new external asset was downloaded. The modular slot meshes
  (head/torso/legs/gloves/boots) are split at runtime by dominant
  bone weight from the existing UAL mannequin
  (`assets/characters/character-ual-standard.glb`, Quaternius,
  CC0 1.0 — see SOURCES.md "Universal Animation Library 1").
- Outfits (`resources/outfits/*.tres`) are original material data.
- hair_helmet and backpack slots have NO geometry: no clean
  CC0/CC-BY modular part on the UAL skeleton exists in the repo or
  `~/workspace/user/files/` (the special-forces operator GLBs there
  have no recorded licence and were not used). The slots stay empty
  in data until a part is sourced — no placeholder meshes.

## Garbaj FPS controller (character controller core — Patrick's order 2026-12-11)
- Author: **Garbaj** (https://github.com/GarbajYT)
- License: **MIT** (Copyright (c) 2021 Garbaj) — full notice in the
  header of `scripts/player_movement.gd`.
- Source: https://github.com/GarbajYT/godot_updated_fps_controller
  (`FPS_controller_4.0/FPS.gd`)
- Use: movement core of `scripts/player_movement.gd` (accel
  selection ACCEL_DEFAULT=7 / ACCEL_AIR=1, direction, gravity_vec,
  velocity lerp, floor snap, ±89° pitch clamp), adapted to read
  InputFrame and driven by the 13-state movement state machine;
  adaptations documented inline in that file.

## Call of Duty Movement in Godot 4 (movement core — Patrick's order 2026-12-15)
- Author: **TheHyper-Dev** (https://github.com/TheHyper-Dev)
- License: **MIT** (Copyright (c) 2024 TheHyper-Dev) — full notice
  in the header of `scripts/player_movement.gd`.
- Source: https://github.com/TheHyper-Dev/Call-of-Duty-Movement-in-Godot-4
- Use: movement core mechanism of `scripts/player_movement.gd`
  (`cod_core`: Quake-style ground friction + projected
  acceleration, sprint/tac/air accel multipliers, tac-sprint
  stamina duration), ported from their C# to GDScript and driven
  by our InputFrame/state machine; adaptations documented inline.
  Replaces the Garbaj velocity-lerp core (snap/look remnants of
  that core remain, credited above).

## AK74U animated viewmodel (2026-12-12)
- "AK74U | FREE ANIMATION" composite by BURNER (@Alexander_Ovelar), CC Attribution — https://sketchfab.com/3d-models/ak74u-free-animation-2ab66220c48b465e9501067667965569
- Gun model "Krinkov - AKS-74u" by N-GONE (@fdfxd2), CC Attribution — https://sketchfab.com/3d-models/krinkov-aks-74u-9f88c016b5524e36850e1961a249dbf1
- Arms "FREE ARMS AND HANDS RIG" by BURNER (@Alexander_Ovelar) — https://sketchfab.com/3d-models/free-arms-and-hands-rig-b7b5691030b44a74ad11ac191771ac02

## Kevin Iglesias Human Soldier Animations FREE (2026-12-13)
- Author: **Kevin Iglesias** — "Human Soldier Animations FREE"
  (downloaded $0; royalty-free for commercial use, attribution
  appreciated).
- Use: third-person assault-rifle aim/shoot/reload, military idle,
  run/strafe legs, retargeted onto the UAL rig
  (`assets/characters/kevin_library_ual.res`,
  `tools/retarget_kevin_ual.gd`). Source GLB kept as reference in
  `assets/characters/kevin-soldier/` (.gdignore, not shipped).

## Basic Shooter Pack — Mixamo (2026-12-13)
- Source: Patrick-supplied `Basic_Shooter_Pack.zip` (Mixamo X Bot +
  rifle clips). Mixamo licence: royalty-free commercial use in
  finished games; raw assets must NOT be redistributed.
- Use: third-person rifle locomotion family (walk/run/strafe L/R/
  walk-back/run-back), aiming idle, fire, grenade toss, hit
  reaction, retargeted onto the UAL rig
  (`assets/characters/basic_shooter_library_ual.res`,
  `tools/retarget_basic_shooter_ual.gd`). Turn/jump/reload clips
  banked in the library, unused. Source FBXs/GLB stay local in
  `assets/characters/basic-shooter/` (.gdignore + gitignored, never
  committed or shipped raw).

- Gunshot recordings: The Free Firearm Sound Library (Ben Jaszczak, Brian Nelson, Kevin Heras, Matthew Nanney), CC0 1.0 — https://opengameart.org/content/the-free-firearm-sound-library
- Foley/UI sounds: Kenney Impact Sounds + Interface Sounds (kenney.nl), CC0 1.0.
- Map PBR textures (Poly Haven, CC0 1.0, 1K sources downscaled to
  512 px derivatives in `assets/textures/polyhaven/`): Rusty
  Painted Metal (Amal Kumar) https://polyhaven.com/a/rusty_painted_metal
  — containers/barrels (desaturated derivative, tinted per container);
  Weathered Planks https://polyhaven.com/a/weathered_planks — crates;
  Asphalt 03 https://polyhaven.com/a/asphalt_03 — ground;
  Concrete Wall 008 https://polyhaven.com/a/concrete_wall_008 —
  barriers/perimeter; Metal Plate https://polyhaven.com/a/metal_plate
  — diamond plate set.
- Sky HDRI: "Kloofendal 48d Partly Cloudy (Pure Sky)" (Poly Haven, Greg Zaal), CC0 1.0 — https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky (1K, converted HDR->EXR, `assets/sky/kloofendal_puresky_1k.exr`).

## Iron Rift: Onslaught assets (2026-12-17)
- Source: Patrick-supplied Iron Rift: Onslaught zip. Characters/props/
  viewmodels AI-generated (Tripo), rig Mixamo-style, environment
  Poly Haven CC0 per source README. No licence file in zip; Patrick's
  call recorded 2026-12-17: CC0/AI-generated, free for commercial.
- Use: decimated dressing/candidates only (`assets/iron-rift/`,
  cranes/props skyline outside walls). Characters (walk/idle/run on 4 of 6;
  breacher no idle, warden walk only, no slide clip) and viewmodel guns/hands banked as
  reference/candidates — core movement, grips, CoD viewmodel and
  UAL rig unchanged. No Iron Rift code/systems used.
