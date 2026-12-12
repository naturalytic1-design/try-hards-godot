# Credits — third-party assets (Try Hards, bukkbeek-arms branch)

## FPS arms + weapon animations (ACTIVE viewmodel — branch bukkbeek-arms, 2026-12-12)
- Author: **bukkbeek** (https://bukkbeek.github.io)
- License: **MIT** — Copyright (c) 2026 bukkbeek. Full notice:
  "Permission is hereby granted, free of charge, to any person obtaining a copy
  of this software and associated documentation files (the "Software"), to deal
  in the Software without restriction, including without limitation the rights
  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
  copies of the Software, and to permit persons to whom the Software is
  furnished to do so, subject to the following conditions: The above copyright
  notice and this permission notice shall be included in all copies or
  substantial portions of the Software. THE SOFTWARE IS PROVIDED "AS IS",
  WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED
  TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
  NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE
  FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
  TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE
  OR THE USE OR OTHER DEALINGS IN THE SOFTWARE."
- Source: https://github.com/bukkbeek/GodotFPS-Template
  (`resources/player/fps_demo_arms.glb`), also on itch.io:
  https://bukkbeek.itch.io/godot-fps-template
- File: `assets/viewmodel/bukkbeek-fps-arms.glb` (1,147,664 B, copied verbatim)
- Use: ACTIVE viewmodel on this branch (scripts/bukkbeek_rig.gd): FPS arms
  mesh + per-weapon gun/ammo meshes + 27 baked fire/reload animations,
  authored by bukkbeek per his README ("3D assets + FPS arms animations by
  bukkbeek"). The template's Pixabay SFX and Mesh2Motion undead animations
  are NOT used or copied. Per the README, the assets are not resold
  standalone; they ship only inside this game.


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
- Use: ACTIVE since the 2026-12-11 FPV rebuild (scripts/fpv_bs_rig.gd): hands are children of forearms, two-bone IK solves arm chain + hand together onto the gun hardpoints. REVIVAL FLAG: Patrick set this rig aside 2026-12-10 for the SMG-direct path, then rejected that FPV 2026-12-11; the BS architecture needs a clean hands-child-of-forearm chain, which this rig has. File in repo: `assets/viewmodel/first-person-arms.glb`.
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

## Delta CAR-15 (ACTIVE viewmodel gun — MP5 slot since per-weapon viewmodels 2026-12-12; FPV rebuild 2026-12-11)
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
