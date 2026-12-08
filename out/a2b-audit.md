# A2 audit — Stream A2b, run fpv-feel-20261208-0105 (2026-12-08 ~04:30 WAT)

Auditor: Stream A2b. Method: `git diff`/`git status` in the worktree,
headless Blender 5.3.0 probes of `out/fpv-blender/fpv-preview-scene.blend`
+ `ak-arms-cooper.blend`, finger-bone census of the actions, frame_0001
viewed directly. Blender version used by A2b: **5.3.0**
(`~/workspace/tools/blender/blender-5.3.0-linux-x64/blender`) — the same
version A2 used for the Mega AK re-export; stuck to throughout.

## Diagnosis of the unshowable preview frames (Lead's viewing confirmed)

`frame_0001`/`frame_0016` (both labelled WALK) show: grey void, the gun
lying flat across the bottom edge (silver), hands floating above the gun,
no walk bob. Measured causes, in order of importance:

1. **Wrong action active — the render never played walk.** The scene's
   `SmartRigArmature` active action is `ads_idle` for the whole 240-frame
   range; the label objects switch (WALK/RUN/SPRINT/STRAFE) but the action
   never changes. Hand world positions at frame 1 vs 16 are IDENTICAL
   (R `(-0.041,-0.32,1.841)` both frames). No bob is possible from a
   static idle. **Fix (A2b): one action per rendered section, set
   explicitly** (`ads_walk` / `tac_sprint` / `ads_strafe` / `ads_idle`).
2. **Gun offset wrong — hands float above it, not gripping.** Measured in
   world space (frame 1, `ads_idle`): right hand `(-0.041,-0.32,1.841)`,
   left hand `(-0.041,-0.584,1.842)`; gun bbox Z `1.529..1.833` (hands
   ABOVE the gun's top), pistol-grip centre ≈ `(Y -0.22, Z 1.66)` — the
   right hand sits 0.10 m ahead of the grip and 0.14–0.22 m above it; the
   left hand sits 0.07–0.12 m ahead of the handguard bottom (Z 1.756) and
   0.09 m above it. The grip spacing itself is right (hands 0.26 m apart
   in Y, matching the Mega AK grip→handguard distance), so the armature
   pose is fine — only the gun mesh offset is wrong. **Fix (A2b): shift
   the gun mesh `(0,-0.10,+0.06)` in armature space.** Re-probe after the
   fix: grip Y now `-0.32` = right-hand Y; handguard Y `-0.565..-0.613`
   centred on left-hand Y `-0.584`; grip Z `1.68..1.76`, handguard bottom
   Z `1.816` vs left-hand Z `1.842` (fingers curl down onto it).
3. **Camera wrong — 0.22 m right of the gun centreline, level, no yaw
   compensation.** Camera X `0.177` vs gun X `-0.041`; forward horizontal
   `(0,-1,0)`. Result: gun bbox NDC x `0.62..0.94` (right edge only),
   y down to `-0.81` (bottom-clipped), axis steep — the "lying flat
   across the bottom edge" read. (Godot compensates the same offset with
   `HIP_POS.x=0.24` + `HIP_YAW=0.18`; the Blender scene had neither.)
   **Fix (A2b): camera X `-0.041` (gun centreline), pitch down 15°**
   (rotation X 75°). Re-probe: hands NDC `(0.50,0.59)` / `(0.50,0.63)` —
   centred, mid-frame. NOTE: X=105° pitches the camera UP 15° (A2b's
   first rebuild used it and the probe caught it: hands at NDC y 0.099);
   X=75° is the correct look-down.
4. **Chrome/grey look — environment, not the gun.** The visible top
   surfaces ARE the real Mega AK materials (`steelBright` receiver top,
   `gunmetal`, walnut handguard/stock) but the world was flat 0.45 grey
   and the only lights were a sun + one point: metals reflected grey →
   chrome, walnut stock sat below the frame. **Fix (A2b): dark world
   (0.03), ground plane at Z=0, key sun + fill + warm rim area light.**
   Materials untouched (do not redesign the gun).
5. **Render cost — Cycles 16 samples, ~13 min / 32 frames.** **Fix
   (A2b): EEVEE.** Blocked at first by missing `libEGL.so.1` (Blender
   5.3 EEVEE needs Vulkan); resolved when the system apt install of
   `blender` pulled in `libegl1` + `mesa-vulkan-drivers` (lavapipe
   software Vulkan). Verified: 640×360 EEVEE frame renders headless.

## Per-file audit — keep / fix / revert

| Change | Verdict | Why |
|---|---|---|
| `scripts/viewmodel.gd` — Mega AK integration (`_build_mega_ak`, `_procedural_root`, `_current_grip/foregrip_pos`, mag-pos `to_local` fix) | **KEEP** | Correct mechanism, measured placement (grip/foregrip constants match the Blender probe: grip `(0,-0.09,0.12)`, foregrip `(0,-0.051,-0.168)`), named pivots `charge`/`magazine` kept addressable, procedural fallback intact. A2b builds tuning on top of it. |
| `scripts/viewmodel_arms.gd` — `DEFAULT_LEFT_TARGET` `(0,-0.07,-0.24)` → `(0,-0.051,-0.168)` | **KEEP** | Matches the Mega AK foregrip; the old value was the procedural gun's. |
| `assets/weapons/mega-ak-wood-stock-rifle.glb` (new) | **KEEP** | The 3dassets.dev Mega AK, Blender 5.3 re-export (plain floats; the original KHR-quantized GLB is refused by Godot's GLTFDocument). Provenance in SOURCES.md. 44,564 tris — over the ~20k mobile target, full detail kept for the MP4 (see decimation decision in the A2b report). |
| `assets/characters/character-weapon-clips.glb` (replaced) + `weapon_library.tres` (regenerated, 216→337 tracks) | **KEEP, with a note** | The regeneration is real Blender cleaning, not corruption: finger-curl rotation tracks on 30 finger joints in the 4 aim actions (`ads_idle`/`ads_strafe`/`ads_walk` 55 tracks, `hipfire` 54) + shoulder-shift location tracks; `knife_swing`/`reload` lose one constant track each to the importer's immutable-track removal (poses identical). Finger bones confirmed present in the `.blend` actions too (40 finger bones across `ads_walk`/`ads_idle`/`tac_sprint`/`ads_strafe`/`hipfire`). Track order changed (alphabetical) and constant finger quats are baked at 30 fps (61 keys of the same value) — bloat, not breakage; file 555,264→560,488 bytes. Verify with `tools/verify_weapon_library.gd` (expects 337 tracks, 0 bad) — A2b runs it before committing. |
| `docs/weapon-retarget-report.md` (updated counts) | **KEEP** | Consistent with the new `.tres` (337 tracks, 20,557 keys, absent bones `["magazine","body","charge"]` = the Cooper gun bones, correctly not clip targets). |
| `tools/verify_weapon_library.gd` (216→337) | **KEEP** | Tripwire updated to the real new total; the substantive check (0 bad tracks) is unchanged. |
| `SOURCES.md` (Mega AK provenance + decimation note) | **KEEP** | Correct provenance (3dassets.dev Mega Weapon Pack, CC0), FPS Guns pack correctly marked FALLBACK ONLY. |
| `out/fpv-blender/ak-arms-cooper.blend` (Cooper unified rig) | **KEEP** | `body` bone Child-Of `mixamorig:RightHand` (influence 1.0), `magazine` Child-Of `body`; mesh vertex groups `body`/`magazine`/`charge`. The gun follows the hand (verified: gun bbox min X moves `-0.073→-0.126→-0.175` across `ads_walk` frames 1/12/24 — the walk sway rides the gun). |
| `out/fpv-blender/ak-arms-cleaned.blend`, `character-*-cleaned.fbx/.glb`, `ak-reload-clips.glb`, `export_cleaned.py`, `measure_*.py`, `loop_check.py`, loop-fix logs + `ual1-jogfwd-fixed.blend`, `full16-strafe-fixed.blend` | **KEEP** | Genuine cleaning work + measurement trail. Note the loop-fix logs only cover jogfwd/strafe; the weapon clips were already 48-frame loops. |
| `out/fpv-blender/fpv-preview-scene.blend` (A2's) | **FIX, don't revert** | Structure is right (Cooper rig + Mega AK + labels + GunRoot), the four defects above are all fixable by offset/camera/action/engine changes. A2b rebuilds it as `fpv-preview-scene-v2.blend`; v1 kept untouched for the record. |
| `out/fpv-blender/preview-frames/frame_0001..0032.png` | **KEEP (do not show)** | Evidence of the broken render, killed mid-frame-32. Never show Patrick. |
| Untracked `.import` files + `*.gd.uid` files + `out/b11-*` translation dumps | **NOT COMMITTED** | Godot-generated noise (`.import`/`.uid` files, frame-delta dumps). A2b commits only the real changes; the `.import` for the Mega AK GLB is needed by Godot, the rest are regenerable. |

## What is genuinely cleaned / available for the preview

Gun-hold clips the game actually plays for the FPV arms (weapon library):
`ads_idle`, `ads_walk`, `ads_strafe`, `tac_sprint`, `hipfire` (+ one-shots
`reload`, `grenade_throw`, `knife_swing`, `weapon_swap` — not movements).
In-game, **run shares the walk clip**: `character_animation.gd` blends
`weapon/ads_walk` by speed (walk 4.8 → run 5.5 m/s); there is NO separate
run clip, and the difference walk→run in-game is speed + procedural bob
amplitude. The preview therefore shows RUN as `ads_walk` labelled RUN —
the same clip the game uses — and says so, rather than faking a run.
`full16-strafe-fixed.blend` holds full-body UAL clips (`walk`, `run`,
`sprint`, `slide`, `crouch_walk`, `jump`, `land`, `mantle`, `strafe_left/
right`, `lean_*`) but those are FULL-BODY clips (arms swing free, no gun
hold) — NOT usable for a hands-on-gun preview, and crouch/slide/jump in
the game are procedural viewmodel poses (camera drop + gun dip/cant) on
top of the aim clip, not separate arm clips. **Missing from the Blender
preview, honestly: run-as-own-clip, crouch, slide, jump, slide-cancel,
mantle/climb.** Those are covered in Godot by the tuning below and will
be shown by the later in-game MP4 (Stream B), not faked here.

## Tac sprint framing (measured)

`tac_sprint`'s world pose drops the gun to waist height (gun bbox Z
`0.737..1.4`, R hand `(-0.102,-0.053,1.094)` — ~64° below horizontal from
the head camera). At the 15° look-down it is entirely out of frame (R
hand NDC y `-0.537`); at 40° look-down the R hand reads at NDC
`(0.535,0.098)` — in frame, low. The left hand swings wide in this clip
(L hand NDC `(0.129,-0.197)` at 40° — out of frame; it leaves the gun in
tac sprint, per the clip). A2b renders the sprint section at 40° look-down
and reports this. The in-game tac pose is different by construction (the
viewmodel gun is a child of the camera; TAC_RAISE rotates it in place),
so the Blender sprint section is an approximation of the clip, not of the
in-game framing — the in-game framing is what the GUT tac-sprint test
measures.

## Definitive reachable-state list (from `PlayerMovement`)

`Pose { STAND, CROUCH, SLIDE, PRONE, DIVE, MANTLE }` + tac sprint flag +
airborne (jump/fall) + slide-cancel (jump mid-slide → bunny hop) +
G-slide (jump + hold Crouch through landing). Speeds: walk 4.8, run 5.5,
tac 7.0, crouch-walk 2.5, slide from 6.6 m/s, eye heights stand 1.7 /
crouch 1.2 / slide 0.7 / prone 0.5. The FPV tuning states are therefore:
walk / run / sprint(tac) / strafe / slide / crouch / prone / dive /
mantle / airborne(jump) / idle. The probe (`tools/fpv_feel_probe.gd`)
measures walk, run, tac_sprint, strafe L/R, slide, crouch, prone,
airborne, idle_rest (snap-back). DIVE and MANTLE exist in movement but
the probe has no phase for them (mantle is scripted 0.5–0.65 s; dive is a
pose entry) — A2b notes them as unmeasured, not faked.
