# Mega sniper class — chassis / wood / battle marksman

Wired 2026-12-21 (branch `mega-sniper`, from `main`). Three guns,
one class base pose, no per-gun code paths beyond data + profile.

## Assets (under-5k bake-first, BLACK CoD)

Source: Mega pack GLBs in `~/workspace/mega-pump-test/guns/`
(chassis-sniper 71,328 tris / wood-sniper 41,256 / battle-marksman
42,640). Pipeline adapted from
`~/workspace/lowpoly-fpv-test/snipers/build_snipers.py`:

1. Bake BEFORE reduction judged: albedo/normal/AO/roughness,
   1024 single atlas, selected-to-active from the full-res mesh
   with iron-fix PBR, cage 4 mm.
2. Planar dissolve 5°, then per-part tri budgets (silhouette
   parts more), hidden brass/copper in the closed mag deleted.
3. Smart UV atlas, smooth + auto-smooth 42°, per-part metallic
   constants, normal strength 0.45.
4. Albedo blackened in the bake (18% saturation kept = accents
   only, AO multiplied). Render-judged correction: under the
   viewmodel emission/env the first pass read light grey, so the
   shipped albedo is darkened to mean sRGB ≈ 7–9 and material
   metallic capped at 0.25 (mirror metal reflected the sky
   white); roughness raised. Guns read BLACK like CoD in FPV;
   wood/olive survive only as dark accent variation.
5. Bolt/charge + magazine split back out as separate nodes
   (vertex-group split after bake) for the bolt-cycle and reload
   OneShots. X mirrored: the pack's bolt handle sits on the gun's
   left; mirrored so the right hand works it.
6. Export GLB, JPEG textures embedded (~0.8 MB each).

7. The Mega snipers ship rail-only (no scope modelled), so a
   72-tri black scope (8-seg tube, objective/ocular cones, mount,
   turret; marksman 60 tris, no turret) is appended as a `scope`
   node in each GLB, centred on the profile sight line.

Result: chassis 4,980 / wood 4,842 / marksman 4,998 tris
(scope included), all under the 5k FPV budget, ~1.0 MB each.
Shipped as
`assets/weapons/{chassis,wood}-sniper-low5k.glb` and
`battle-marksman-low5k.glb` with `.import` sidecars.
Honest note: the lowpoly test judged under-5k close-up FPV a FAIL
on detail (rail/bolt/handguard silhouette); Patrick's locked rule
is under-5k bake-first regardless — render stills in
`out/mega-sniper/` are the judge surface.

## Wiring

- Kinds appended: `CHASSIS_SNIPER=6`, `WOOD_SNIPER=7`,
  `BATTLE_MARKSMAN=8` (saved ints never shift).
- `resources/guns/{chassis_sniper,wood_sniper,battle_marksman}.tres`
  GunData, category SNIPER, semi only, scope `ads_fov` 18/18/26,
  recoil pattern + recovery + visual Curves in `resources/recoil/`.
  Balance vs 100 HP, no one-tap headshot (standing rule):
  chassis 42 dmg / head 84, 40 rpm bolt; wood 45/90, 36 rpm bolt;
  marksman 20/40, 300 rpm semi. Audio reuses AK fire/reload at
  lower pitch (0.62–0.78) — no dedicated sniper ogg exists yet.
- Loadout: `is_gun_kind` is registry-driven (`GUN_PATHS`), loadout
  UI lists all 7 guns. TPS hold mapping + aim-punch weights added.
- FPV: profiles in `fpv_bs_rig.weapon_profile` (grip at origin,
  muzzle -Z, scope line y=0.175), per-gun grip pose JSONs in
  `resources/fpv_hand_poses_*.json` (own contacts/curl, support
  hand forward per `base-poses/BASE_POSE_SNIPER.jpg`),
  `modular_sniper` pivot profile in `viewmodel_spec.gd`
  (low-right hip, ADS pulled back for scope eye relief).
  Procedural-first: idle/sway/bob/ADS/recoil derive from the one
  class base pose (`WeaponPoseSystem.class_base_data` SNIPER) +
  spring + recoil Curve. No baked idle/sway/grip clips.
- Bolt reload/cycle OneShot: `bolt_cycle` clip (lift/pull/push/
  lock, right hand to bolt ball, left stays on forend) plays on
  every bolt-gun shot, unscoping first; empty reload racks the
  bolt through the shared reload clip's charge phase. Marksman
  is semi — no bolt clip. `GunData.bolt_action/bolt_cycle_secs`
  carry the data; combat rpm interval locks the next shot.
- Scope ADS: `ads_fov` clamp widened to 12 so 18/26 actually
  zoom; crosshair already hides in ADS. No reticle overlay —
  the modelled scope is the sight picture. Viewmodel material
  lift now multiplies `albedo_color` instead of replacing it
  (plain-colour scope material was being repainted light grey).
- Cancels inherit `ActionCancel` unchanged (swap/tac-sprint kill
  reload+ADS, slide keeps ADS, fire blocked mid-reload). No
  sniper-specific cancel rules.

## Verify

- `test/test_mega_sniper.gd` — GunData, bolt flags, loadout,
  cancel inheritance, profile/pose contact match, GLB <5k tris
  with separate bolt/mag nodes, bolt clip track.
- `tools/mega_sniper_capture.tscn` — hip/ADS/bolt/reload stills
  per gun into `out/mega-sniper/` + palm-error measures.
