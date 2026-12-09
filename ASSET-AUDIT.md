# STEP 0 — Asset Audit (Try Hards FPV worktree)

- **Worktree:** `~/workspace/try-hards-fpv-feel`, branch `100x/fpv-feel`, HEAD `cbf894b`
- **Date:** 2026-12-09 (WAT)
- **Read-only:** no project file was modified. Audit scripts and logs live in `out/audit/` (`audit.py`, `audit.gd`, `inventory.txt`, `logs/`).
- **Tools:** Blender 4.2 headless + Blender 5.3 (`~/workspace/tools/blender/blender-5.3.0-linux-x64/blender` — required: the `.blend` working files are zstd-compressed and Blender 4.2 fails to read them with "not a blend file"), Godot 4.7.2 headless.
- **Note:** the worktree already had uncommitted modifications before the audit (`M scripts/viewmodel.gd`, `M test/test_gun.gd`, `M test/test_viewmodel_arms_ik.gd`, `M test/test_viewmodel_draw_swap.gd`, `M test/test_viewmodel_fpv_feel.gd`); those are not from the audit.

## 1. Inventory (res://, excluding `.git`, `addons/gut`, `android/build`, `out/`)

| Type | Count |
|---|---|
| `.glb` | 69 |
| `.gltf` | 41 |
| `.fbx` | 1 |
| `.blend` | 0 (all blends live in `out/fpv-blender/`, ~20 files) |
| `.obj` | 0 |
| `.tscn` | 6 |
| `.tres` | 10 |
| `.gd` | 151 |
| `.png` | 8 |
| `.jpg` | 5 |
| `.ogg` | 9 |
| `.wav` | 0 |

Key files: `assets/characters/character-ual-standard.glb` 7,618,436 B; `character-ual2-standard.glb` 8,091,444 B; `character-cinevva-wz-adjusted.glb` 8,046,404 B; `character-mixamo-full16.glb` 6,093,996 B; `character-weapon-clips.glb` 560,488 B; `character-transitions.glb` 496,084 B; `character-ads-diagonals.glb` 145,148 B; `character-dive.glb` 74,236 B; `character-mantle.glb` 75,760 B; `character-mantle-med.glb` 75,764 B; `assets/viewmodel/ak-viewmodel-hands.glb` + `.fbx` 3,813,560 B each; `assets/weapons/mega-ak-wood-stock-rifle.glb` 1,808,480 B; `assets/weapons/rifle-quaternius-zombie.glb` 109,920 B; `assets/weapons/pistol-kenney.glb` 24,144 B; `assets/characters/ual_library.tres` 6,693,506 B; `extra_library.tres` 6,978,864 B; `weapon_library.tres` 1,341,952 B; `out/fpv-blender/character-ual-standard-cleaned.fbx` 22,230,092 B; `out/fpv-blender/ak-arms-cleaned.blend` 1,920,469 B; `out/fpv-blender/ak-reload-clips.glb` 3,122,592 B. The 69 `.glb` + 41 `.gltf` are mostly map props (Kenney/KayKit/Zombie Streets); full paths + sizes are in `out/audit/inventory.txt`.

## 2. Per-model numbers

### A. Viewmodel hands — `assets/viewmodel/ak-viewmodel-hands.glb` (the hands rebuild)
- Armatures: `VM_Arms` **39 bones**, `VM_Gun` **3 bones** (`gun_root`, `charge`, `magazine`). Finger bones: **30 total, 15 per hand** (Index/Middle/Ring/Pinky x3 + Thumb x3).
- Arm length shoulder → middle fingertip: **1.0618 m** (GLB) / 1.0504 m (source `.blend`) — deliberately oversized ~2.5x real scale for the viewmodel (upper_arm 0.340 m, forearm 0.329 m, hand 0.084 m; palm mesh 0.259–0.269 m wide).
- Forearm thickness: **0.080 x 0.080 m** (forearm mesh local bounds, tube length 0.388 m).
- Triangles: **arms 23,392 total (11,696 per hand)** — finger segments 15x556, knuckles 4x352, palm 720, cuff 1,152, forearm 76 per hand. Gun meshes **44,564 tris** (matches sourcing manifest). GLB total 68,116 tris.
- Gun length: combined bounds **(0.059, 0.770, 0.210) m**, longest **0.770 m**.
- Materials: `GloveCamo` (all finger/palm/cuff meshes), `GloveSeam` (knuckle meshes), `SleeveDark` (forearm meshes) — **all flat colours, NO image textures**. Gun materials: gunmetal, steelBright, alloyDark, walnut, emberGreen, rubber, brass, copper — also no image textures.
- Actions: **12, all 1.00 s (24 frames @ 24 fps)** — 6 gun actions (`ak arms hip/tacsprint/slide/ads/inspect/reloadstage`, moving 3 bones) + 6 arms actions (`arms ak hip/tacsprint/slide/ads/inspect/reloadstage`, moving all 39 bones). **These are static poses, NOT locomotion cycles** — no walk/run/sprint animation exists in the viewmodel; bob/sway is procedural in `scripts/viewmodel.gd`. Wired: `viewmodel.gd:963–1004` `_set_pose()` plays the paired `"ak arms <pose>"` + `"arms ak <pose>"` on two split AnimationPlayers (built at lines 2145–2226). Confirmed by Godot audit: 12 anims, gun actions 2 tracks (reloadstage 4), arms actions 37 tracks.
- **Scale flags: all 10 gun meshes have scale != 1 (0.005–0.328)** — scale not applied; geometry is stored at source scale with node scale compensating. (Godot reports some gun mesh AABBs with a 2.0 m component for the same reason — mesh-local, pre-node-scale; the Blender world bounds 0.770 m are the true size.)
- **Junk in the export: two unparented `Icosphere` meshes, 2.0 m diameter, 80 tris each, no materials** — must be deleted before shipping this GLB.
- **Discrepancy: `out/fpv-blender/hands-rebuild/exports/verify-glb.json` claims only the hip pose has gun/arms actions (all other poses false). The GLB actually contains all 6 poses as actions** (verified in Blender 4.2 and Godot independently). The verify script is wrong/stale — the asset is fine; do not "fix" the GLB based on that JSON.

### B. Gun standalone — `assets/weapons/mega-ak-wood-stock-rifle.glb`
- **44,564 tris** (verified twice: manifest + parser). Parts: EMPTY `wood-stock-rifle` root; EMPTY `charge` + mesh `charge.001`; EMPTY `magazine` + 3 meshes (brass, copper, gunmetal). **NO muzzle, bolt, trigger, or sight markers/empties.**
- 4 actions: `charge-open/close` 0–48 frames, `magazine-open/close` 0–58 frames (rigid node-transform clips, 0 bones moved; Godot: 2.00 s / 2.40 s, 1 track each). Combined bounds (0.059, 0.770, 0.227) m, longest 0.770 m. Same unapplied scales as in the viewmodel GLB (0.005–0.328).

### C. Body — UAL rigs (`assets/characters/`)
- **UAL1 `character-ual-standard.glb`:** 65 bones, Unreal-style names (`root`, `pelvis`, `spine_01/02/03`, `neck_01`, `Head`, `clavicle_l`, `upperarm_l`, `lowerarm_l`, `hand_l`, `index/middle/pinky/ring/thumb_01–04_l/r`, `thigh/calf/foot/ball_l/r`). **40 finger bones** (20/hand). Arm length 0.779 m. Mesh `Mannequin` 13,743 tris (Godot: 13,744), materials `M_Main` + `M_Joints`, **no textures**, T-pose bounds (1.944, 0.370, 1.829) m. **43 actions**, each moving all 65 bones: Idle_Loop, Walk_Loop, Sprint_Loop, Jog_Fwd, Crouch_Fwd/Idle, Jump (start/loop/land), Roll, Death01, Hit_Chest/Head, Pistol_Idle/Reload/Shoot/Aim (down/neutral/up), Punch, Swim, Sitting, Dance, Driving, Fixing_Kneeling, Interact, PickUp_Table, Push, Spell, Sword. **NO slide, NO rifle ADS/reload, NO tac sprint.**
- **UAL2 `character-ual2-standard.glb`:** 65 bones, same rig, arm length 0.779 m. **43 actions** incl. `Slide_Start` (0–20), `Slide_Loop` (0–48), `Slide_Exit` (0–12), `ClimbUp_1m` (0–16), `LayToIdle` (0–37), `Walk_Carry_Loop`, `NinjaJump_*`, `Hit_Knockback`, `Melee_Hook`, `Shield_Dash`. **No rifle reload.**
- `RIG_PATH` in `main.gd` = UAL standard — this is the live body rig.

### D. Old arms/body — Cinevva (`character-cinevva-wz-adjusted.glb`)
- `SmartRigArmature`, **72 bones**, Mixamo names (`mixamorig:`), **40 finger bones** (4 segments per finger per hand), plus `LeftWeapon`/`RightWeapon` bones. Mesh 22,117 tris, **one material with three 2048x2048 image textures** (`Image_0/1/2`). **44 actions** (Idle 4.00 s, Casual_Walk 4.17 s, Walk_* 1.33 s, Sprint 0.67 s, Sprint Enter 0.83 s, Slide/Slide Start/Slide Exit, Pistol Idle/Reload/Aim, Crouch Idle, Climb*, Jump, RunFast, Running, Dead, Bandage, Consume, Chest Open), each moving 66 bones.
- **Skeleton mismatch:** UAL = 65-joint Unreal names; Cinevva = 72-joint Mixamo names. Clips cannot be shared without retargeting.

### E. Weapon-clip / single-move files (all on the Cinevva/Mixamo skeleton, NOT UAL, NOT VM_Arms)
- `character-weapon-clips.glb`: two armatures — `GAME_RIG_Body` (34 bones, 0 finger bones) and `SmartRigArmature` (69 bones, 40 finger bones). **9 actions, all 2.00 s (1–48 frames): `ads_idle`, `ads_strafe`, `ads_walk`, `grenade_throw`, `hipfire`, `knife_swing`, `reload`, `tac_sprint`, `weapon_swap`.** This is the only source of a `tac_sprint` and a rifle `reload` clip — on the wrong skeleton.
- `character-mixamo-full16.glb`: 72 bones, **16 actions**: `idle`, `walk`, `run`, `sprint`, `strafe_left/right`, `slide`, `mantle`, `jump`, `land`, `crouch_idle`, `crouch_walk`, `death`, `lean_left/right`.
- `character-transitions.glb`: **9 transition anims, all 0.29 s**: `crouch_to_prone`, `jump_to_land`, `slide_to_crouch/idle/jump/sprint`, `sprint_to_slide`, `stand_to_prone`, `walk_to_sprint`.
- `character-ads-diagonals.glb`: 66 bones, 2 anims `ads_walk_fl/fr` 2.00 s, 24 tracks.
- `character-dive.glb`: 66 bones, `dive` 1.04 s, 62 tracks. `character-mantle.glb`: 66 bones, `mantle` 1.04 s, 64 tracks. `character-mantle-med.glb`: 66 bones, `mantle_med` 1.04 s, 64 tracks.

### F. Animation libraries (`.tres`)
- `ual_library.tres`: **87 animations** (all UAL1+UAL2 clips incl. `Slide`, `Slide_Start/Exit`, `Sprint`, `Walk`, `Pistol_Idle/Reload/Shoot`, `strafe_left/right` 1.07 s, plus farm/sword/dance filler). 56 tracks each.
- `weapon_library.tres`: **9 animations** (same as weapon-clips: `ads_idle`, `ads_strafe`, `ads_walk`, `grenade_throw`, `hipfire`, `knife_swing`, `reload`, `tac_sprint`, `weapon_swap`), 2.00 s each.
- `extra_library.tres`: **74 animations** (Cinevva set incl. `Idle` 4.00 s, `Walk Forward`, `Sprint`, `Slide`, `Pistol Reload`, `dive` 1.04 s, `mantle` 3.87 s, `mantle_med` 1.04 s, `crouch_to_prone`, `slide_to_*`, `strafe_left/right`), 62–68 tracks.
- Blender note: `ak-arms-cleaned.blend` (Blender 5.3) contains `GAME_RIG_Body` 34 bones + `SmartRigArmature` 66 bones, arm length ~0.85 m; the 5.3 Action API read returned 0 bones moved for the rebuild actions while the Blender 4.2 GLB import read them correctly (39/3 bones) — the GLB numbers are authoritative.

### G. Other assets
- Quaternius rifle `rifle-quaternius-zombie.glb`: **2,103 tris**, one material `Atlas`, AABB (0.114, 0.518, 1.636) m. Kenney pistol `pistol-kenney.glb`: **350 tris** (64 + 286), materials grey/greyDark/dark — a toy-style pistol, **not wired to the viewmodel**. The Mega service pistol was sourced (CC0) but never integrated into `assets/`.
- Audio: 9 `.ogg` files, 0 `.wav`. Textures: only the Cinevva rig's three 2048x2048 images in the game tree; the Mega guns and viewmodel arms carry PBR material properties but **no image textures**.

## 3. Scenes
- **No `player.tscn` and no weapon `.tscn` exist** — the scene is built entirely in code. `main.tscn` is only `[gd_scene load_steps=2 format=3]` with a `Node3D "Main"` running `scripts/main.gd`.
- `main.gd` builds: ViewRig + `Camera3D` (**FOV 80** = `GameConfig.DEFAULT_FOV`, **near 0.05**, far 500, current), CharacterAnimation with the UAL rig, and the viewmodel via `_build_viewmodel(camera, combat, movement)` — **`camera.add_child(vm)`**, `vm.setup(combat, movement, feel, camera)`. The gun is parented under the camera through the viewmodel node.
- **Viewmodel camera / SubViewport:** `viewmodel.gd` render path default is `RenderMode.CAMERA_CHILD` (`@export var render_mode`); a SubViewport path exists and is implemented (`_build_subviewport`, own camera, own WorldEnvironment with BG_CLEAR_COLOR, ambient color (0.55, 0.58, 0.62) energy 1.0, plus a DirectionalLight3D `ViewmodelKey`, shadows off) but is **NOT active by default**.
- Fallback in code: `_build_fallback_viewmodel` builds a procedural box gun (Receiver/Barrel/Grip/Magazine/Sight + Muzzle node) only if the viewmodel script is missing — not used while `scripts/viewmodel.gd` exists.

## 4. Environment
- `project.godot`: renderer **`gl_compatibility`** (both desktop and mobile), default clear color (0.53, 0.66, 0.79, 1.0), main scene `res://main.tscn`, viewport 1920x1080.
- Main environment (`main.gd` `_build_environment`): WorldEnvironment, BG_SKY, ProceduralSkyMaterial (top (0.35,0.55,0.75), horizon (0.85,0.75,0.6), ground bottom (0.2,0.18,0.15), ground horizon (0.7,0.65,0.55), sun_angle_max 30.0), ambient light source SKY, energy 0.7.
- **Fog: "fog" appears 0 times in `main.gd` and `viewmodel.gd`; neither WorldEnvironment sets `fog_enabled`. Volumetric fog is off.** (The `gl_compatibility` renderer does not support SDFGI/volumetric fog anyway.)

## 5. PASS / FAIL against the targets

| Target | Result | Evidence |
|---|---|---|
| Forearm thickness ≥ 0.07 m | **PASS** | Viewmodel forearms 0.080 x 0.080 m. (UAL/Cinevva are single-mesh bodies — not separately measurable; N/A there.) |
| Glove and sleeve materials exist | **PASS** | `GloveCamo`, `GloveSeam`, `SleeveDark` in the viewmodel GLB. Caveat: all flat colours, no image textures. |
| Finger bones exist | **PASS** | VM_Arms 30 (15/hand); UAL 40 (20/hand); Cinevva 40. |
| Animations: idle | **PASS** | Viewmodel `hip` pose 1.00 s; UAL `Idle_Loop`/`Idle` 2.50–4.00 s; Cinevva `Idle` 4.00 s. |
| Animations: walk | **PARTIAL** | Body: UAL `Walk_Loop`/`Walk` 1.33 s, Cinevva `Walk Forward` 1.33 s. **Viewmodel: NO walk cycle — procedural bob only.** |
| Animations: sprint | **PARTIAL** | Body: UAL `Sprint_Loop`/`Sprint` 0.67 s, Cinevva `Sprint` 0.67 s. **Viewmodel: NO sprint cycle — static `tacsprint` pose only.** |
| Animations: slide | **PARTIAL** | Body: UAL2 `Slide/Start/Exit`, Cinevva `Slide` 2.00 s. Viewmodel: static `slide` pose 1.00 s only. |
| Animations: reload | **PARTIAL** | Body: UAL `Pistol_Reload` 1.67 s only — **no rifle reload on UAL**. Viewmodel: static `reloadstage` pose 1.00 s only (staging, not a full reload). Only full rifle `reload` clip in the project is in `weapon_library`/`character-weapon-clips.glb` on the Cinevva skeleton (wrong skeleton for both UAL and VM_Arms). |
| Animations: pistol | **FAIL (viewmodel) / PASS (body)** | Body: UAL/Cinevva `Pistol_Idle/Reload/Shoot/Aim` exist. **Viewmodel: NO pistol viewmodel at all** — only the 350-tri Kenney toy pistol mesh, not wired to the viewmodel; the Mega pistol was never integrated. |
| Arms under 15,000 triangles | **PASS per arm / FAIL combined** | One arm 11,696 tris (PASS). **Both arms together 23,392 tris (FAIL vs 15,000 if the target covers the pair).** Plus 160 tris of junk Icospheres. |
| Gun length ~0.7 m | **PASS** | 0.770 m combined bounds (both standalone Mega AK and viewmodel copy). |
| Volumetric fog off | **PASS** | No fog settings anywhere; `gl_compatibility` renderer. |

## 6. Audit table

| Item | Exists? | Evidence (numbers) | Action |
|---|---|---|---|
| Viewmodel arms rig (VM_Arms) | Yes | 39 bones, 30 finger bones, arms 23,392 tris, forearm 0.080 m, arm length 1.0618 m | **Keep** — but decimate to get the pair under 15,000 tris if that target is for both arms (fix in Blender script) |
| Glove + sleeve materials | Yes | GloveCamo, GloveSeam, SleeveDark; flat colours, 0 image textures | **Keep** — add camo texture images in Blender if visual detail is wanted (fix in Blender script) |
| Viewmodel gun (Mega AK) | Yes | 44,564 tris, 0.770 m long, charge + magazine parts present | **Keep** — apply scales (0.005–0.328 on all 10 gun meshes) in Blender (fix in Blender script) |
| Muzzle / bolt / trigger / sight markers | **No** | 0 marker empties in the Mega AK GLB | **Fix in Blender script** — add marker empties to the gun rig |
| Junk Icospheres in viewmodel GLB | Yes (bad) | 2 x 2.0 m diameter, 80 tris each, no material, unparented | **Fix in Blender script** — delete before re-export |
| Viewmodel walk / sprint / run cycles | **MISSING** | 0 locomotion actions in VM GLB; only 6 static 1.00 s poses (hip/tacsprint/slide/ads/inspect/reloadstage) | **Retarget animation** — retarget UAL/Cinevva walk/sprint onto VM_Arms, or author poses in Blender; procedural bob is the current stand-in for motion |
| Viewmodel full rifle reload | **MISSING** | Only static `reloadstage` pose (1.00 s); Mega AK has `magazine-open/close` node clips (0–58 frames) | **Fix in Blender script** — build the reload from the magazine clip + wrist Child Of swap per the Haydn Cooper method |
| Viewmodel pistol | **MISSING** | No pistol viewmodel; Kenney pistol 350 tris not wired; Mega pistol never integrated into `assets/` | **REPORT AS MISSING** — integrate the sourced Mega pistol and build its viewmodel poses (Blender) |
| Body idle / walk / sprint / slide | Yes | UAL: Idle 2.50 s, Walk 1.33 s, Sprint 0.67 s, Slide (UAL2) 2.00 s; Cinevva: same set + Slide Start/Exit | **Keep** |
| Body rifle reload | **MISSING** | No rifle reload on UAL (65-bone) rig | **Retarget animation** — retarget the Cinevva `reload` (2.00 s, weapon_library) onto UAL, or author in Blender |
| Body tac sprint | **MISSING** | No tac sprint on UAL; exists only as `tac_sprint` 2.00 s in weapon-clips on the Cinevva skeleton | **Retarget animation** — retarget Cinevva `tac_sprint` onto UAL |
| Body pistol animations | Yes | UAL + Cinevva: Pistol_Idle/Reload/Shoot/Aim (1.67 s / 0.63 s / 0.17 s) | **Keep** |
| Dive / mantle / transitions | Yes | `dive` 1.04 s, `mantle`/`mantle_med` 1.04 s, 9 transitions 0.29 s each (Cinevva skeleton) | **Keep** — retarget to UAL if the live rig must play them |
| Viewmodel SubViewport / separate camera | Exists in code, not active | `render_mode` default CAMERA_CHILD; `_build_subviewport` implemented but unused by default | **Keep** — switch render mode in Godot if the separate-camera look is wanted (fix with Godot) |
| Volumetric fog off | Yes | 0 fog settings in main.gd/viewmodel.gd; renderer `gl_compatibility` | **Keep** |
| Gun sourcing report | Yes | `~/workspace/try-hards-godot/references/gun-assets/SOURCING.md` read first; Mega AK 44,564 tris confirmed twice | **Keep** |

## Blockers for later work
1. **No pistol viewmodel and no viewmodel locomotion cycles** — the two biggest gaps for the FPV rebuild; the viewmodel currently plays static poses + procedural bob only.
2. **No full rifle reload on any rig the live game can play** — the only reload clip lives on the Cinevva skeleton; UAL (live body) and VM_Arms (live viewmodel) both lack it.
3. **Skeleton split** — UAL (65 bones, Unreal names) vs Cinevva (72 bones, Mixamo names); every cross-rig clip needs retargeting.
4. **Viewmodel GLB hygiene** — junk 2 m Icospheres and unapplied gun scales must be cleaned in Blender before any re-export.
5. **`verify-glb.json` is wrong** — it claims only the hip pose has actions; the GLB has all 6. Trust the GLB, not that JSON; the verify script needs fixing, not the asset.
6. **Tooling note** — Blender working files are zstd-compressed (Blender 5.3 only); Blender 4.2 cannot open them.

Not yet played by a person.
